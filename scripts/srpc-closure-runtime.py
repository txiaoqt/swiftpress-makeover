"""Own a separate internal-network QA copy for committed install/runtime checks.

Never replaces a retained DB or volume. Source is read-only; only this newly
named container is writable. Secrets are synthetic and outside evidence.
"""
import importlib.util
import json
import re
import secrets
import subprocess
import time
import sys
sys.dont_write_bytecode=True
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'qa-local-evidence/srpc/closure'
OUT.mkdir(parents=True,exist_ok=True)
PRIVATE=ROOT/'node_modules/.cache/srpc-closure/private.json'
PRIVATE.parent.mkdir(parents=True,exist_ok=True)
SOURCE='supabase_db_swiftpress-unified-acceptance-20261115'
TARGET='swiftpress-srpc-closure-8754d8a'
NETWORK=TARGET+'-internal'
VOLUME=TARGET+'-db'
def run(args,data=None,timeout=120):
    r=subprocess.run(args,input=data,capture_output=True,timeout=timeout)
    if r.returncode:
        (OUT/'last-command-error.txt').write_bytes(r.stderr)
        raise RuntimeError('Local closure command failed; inspect sanitized/local diagnostic file')
    return r.stdout
def sql(container,source,user='supabase_admin'):
    return run(['docker','exec','-i',container,'psql','-U',user,'-d','postgres','-X','-qAt','-v','ON_ERROR_STOP=1'],source.encode()).decode().strip()
assert sql(SOURCE,'SELECT count(*) FROM supabase_migrations.schema_migrations','postgres')=='313'
assert sql(SOURCE,"SELECT md5(replace(pg_get_functiondef('swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure),chr(13),''))",'postgres')=='818fea9656874a0d27a22706b886964b'
if not PRIVATE.exists():
    PRIVATE.write_text(json.dumps({'database_password':secrets.token_hex(24),'jwt_secret':secrets.token_hex(32),
        'validator_secret':secrets.token_hex(32),'analyzer_secret':secrets.token_hex(32)}))
private=json.loads(PRIVATE.read_text())
names=run(['docker','ps','-a','--format','{{.Names}}']).decode().splitlines()
if TARGET not in names:
    assert NETWORK not in run(['docker','network','ls','--format','{{.Name}}']).decode().splitlines()
    assert VOLUME not in run(['docker','volume','ls','--format','{{.Name}}']).decode().splitlines()
    run(['docker','network','create','--internal','--label','swiftpress.task=srpc-closure',NETWORK])
    run(['docker','volume','create','--label','swiftpress.task=srpc-closure',VOLUME])
    run(['docker','run','-d','--name',TARGET,'--label','swiftpress.task=srpc-closure','--network',NETWORK,
         '-p','127.0.0.1:58482:5432','-v',VOLUME+':/var/lib/postgresql/data',
         '-e','POSTGRES_PASSWORD='+private['database_password'],
         'public.ecr.aws/supabase/postgres:17.6.1.165','postgres','-c','cron.launch_active_jobs=off','-c','log_statement=none'])
info=json.loads(run(['docker','inspect',TARGET]))[0]
assert info['Config']['Labels']['swiftpress.task']=='srpc-closure'
assert info['HostConfig']['NetworkMode']==NETWORK
assert any(m.get('Name')==VOLUME for m in info['Mounts'])
assert all(p['HostIp']=='127.0.0.1' for values in info['HostConfig']['PortBindings'].values() for p in values)
assert json.loads(run(['docker','network','inspect',NETWORK]))[0]['Internal']
for attempt in range(30):
    ready=subprocess.run(['docker','exec',TARGET,'pg_isready','-U','postgres'],capture_output=True)
    if ready.returncode==0: break
    time.sleep(1)
assert ready.returncode==0
if sql(TARGET,"SELECT to_regclass('supabase_migrations.schema_migrations') IS NULL")=='t':
    assert sql(TARGET,"SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'")=='0'
    roles=run(['docker','exec',SOURCE,'pg_dumpall','-U','postgres','--roles-only','--no-role-passwords']).decode()
    existing=set(sql(TARGET,'SELECT quote_ident(rolname) FROM pg_roles').splitlines())
    roles='\n'.join(line for line in roles.splitlines() if not ((m:=re.fullmatch(r'CREATE ROLE (.+);',line)) and m[1] in existing))
    sql(TARGET,roles)
    # Reuse the already-reviewed installer-default cleanup, not a new ACL policy.
    restore_source=(ROOT/'scripts/srpc-restore-local-qa.py').read_text()
    cleanup=re.search(r'sql\(TARGET, """(DO \$clear\$.*?)"""\)',restore_source,re.S).group(1)
    sql(TARGET,cleanup)
    archive=run(['docker','exec',SOURCE,'pg_dump','-U','postgres','-d','postgres','-Fc'])
    run(['docker','exec','-i',TARGET,'pg_restore','-U','supabase_admin','-d','postgres','--clean','--if-exists','--exit-on-error'],archive)
    spec=importlib.util.spec_from_file_location('srpc_qualifier',ROOT/'scripts/srpc-qualify-restore.py')
    qualifier=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(qualifier)
    source,target=qualifier.snapshot(SOURCE),qualifier.snapshot(TARGET)
    differences={kind:[key for key in set(a)|set(target[kind]) if a.get(key)!=target[kind].get(key)]
                 for kind,a in source.items() if isinstance(a,dict) and a!=target[kind]}
    assert source==target, differences
    (OUT/'restored-313-equivalence.json').write_text(json.dumps({'all_categories_equal':True,'source_migrations':313}))
versions=set(sql(TARGET,'SELECT version FROM supabase_migrations.schema_migrations').splitlines())
for path in sorted((ROOT/'supabase/migrations').glob('*.sql')):
    if path.name[:14]>'20261201194500' or path.name[:14] in versions: continue
    assert path.name[:14] in {'20261201191000','20261201191100','20261201192000','20261201193100','20261201194500'}
    source=path.read_text(encoding='utf-8-sig')
    sql(TARGET,source,user='postgres')
    escaped=source.replace("'","''")
    sql(TARGET,f"INSERT INTO supabase_migrations.schema_migrations(version,name,statements) VALUES('{path.name[:14]}','{path.stem[15:]}',ARRAY['{escaped}'])",user='postgres')
count=int(sql(TARGET,'SELECT count(*) FROM supabase_migrations.schema_migrations'))
assert count in (318,321)
record={'container':TARGET,'id':info['Id'],'network':NETWORK,'internal':True,'loopback_db_port':58482,
        'migrations':count,'source_modified':False,'retained_canonical_modified':False}
(OUT/'runtime-environment.json').write_text(json.dumps(record,indent=2))
print(json.dumps(record))

if '--services' in sys.argv:
    import base64
    import hashlib
    import hmac
    def token(role):
        enc=lambda value:base64.urlsafe_b64encode(json.dumps(value,separators=(',',':')).encode()).rstrip(b'=')
        unsigned=enc({'alg':'HS256','typ':'JWT'})+b'.'+enc({'role':role,'iss':'supabase','iat':int(time.time()),'exp':int(time.time())+86400})
        return (unsigned+b'.'+base64.urlsafe_b64encode(hmac.new(private['jwt_secret'].encode(),unsigned,hashlib.sha256).digest()).rstrip(b'=')).decode()
    private.setdefault('anon_key',token('anon'))
    private.setdefault('service_key',token('service_role'))
    PRIVATE.write_text(json.dumps(private))
    # Passwords belong only to this new task copy. Never import hosted credentials.
    for role in ('authenticator','supabase_auth_admin','supabase_storage_admin'):
        sql(TARGET,f"ALTER ROLE {role} PASSWORD '{private['database_password']}'",'supabase_admin')
    host_network=TARGET+'-host'
    if host_network not in run(['docker','network','ls','--format','{{.Name}}']).decode().splitlines():
        run(['docker','network','create','--label','swiftpress.task=srpc-closure',
             '--opt','com.docker.network.bridge.enable_ip_masquerade=false',host_network])
    host_info=json.loads(run(['docker','network','inspect',host_network]))[0]
    assert host_info['Labels']['swiftpress.task']=='srpc-closure'
    assert host_info['Options']['com.docker.network.bridge.enable_ip_masquerade']=='false'
    if host_network not in info['NetworkSettings']['Networks']:
        run(['docker','network','connect',host_network,TARGET])
    if sql(TARGET,'SHOW listen_addresses')!='*':
        sql(TARGET,"ALTER SYSTEM SET listen_addresses='*'",'supabase_admin')
        run(['docker','restart',TARGET])
        for attempt in range(30):
            if subprocess.run(['docker','exec',TARGET,'pg_isready','-U','postgres'],capture_output=True).returncode==0: break
            time.sleep(1)
        assert sql(TARGET,'SHOW listen_addresses')=='*'
    record.update(host_network=host_network,outbound_masquerading=False,published_bindings='loopback only')
    (OUT/'runtime-environment.json').write_text(json.dumps(record,indent=2))
    def service(suffix,image,environment,port=None,mounts=()):
        name=TARGET+'-'+suffix
        if name in run(['docker','ps','-a','--format','{{.Names}}']).decode().splitlines():
            current=json.loads(run(['docker','inspect',name]))[0]
            assert current['Config']['Labels']['swiftpress.task']=='srpc-closure'
            assert current['State']['Running'], 'Retain failed container for diagnosis; do not recreate'
            return
        args=['docker','run','-d','--name',name,'--label','swiftpress.task=srpc-closure','--network',host_network]
        if port: args+=['-p',port]
        for source,destination in mounts: args+=['-v',str(source)+':'+destination]
        for key,value in environment.items(): args+=['-e',key+'='+value]
        run(args+[image])
    db=lambda role:'postgres://'+role+':'+private['database_password']+'@'+TARGET+':5432/postgres'
    service('rest','public.ecr.aws/supabase/postgrest:v16.1',{
        'PGRST_DB_URI':db('authenticator'),'PGRST_DB_SCHEMAS':'public,storage','PGRST_DB_ANON_ROLE':'anon',
        'PGRST_JWT_SECRET':private['jwt_secret'],'PGRST_LOG_LEVEL':'warn'})
    service('auth','public.ecr.aws/supabase/gotrue:v2.196.0',{
        'GOTRUE_API_HOST':'0.0.0.0','GOTRUE_API_PORT':'9999','GOTRUE_DB_DRIVER':'postgres',
        'GOTRUE_DB_DATABASE_URL':db('supabase_auth_admin'),'GOTRUE_DB_MIGRATIONS_PATH':'/usr/local/etc/auth/migrations',
        'GOTRUE_JWT_SECRET':private['jwt_secret'],'GOTRUE_JWT_AUD':'authenticated','GOTRUE_JWT_ADMIN_ROLES':'service_role',
        'GOTRUE_DISABLE_SIGNUP':'true','GOTRUE_SITE_URL':'http://127.0.0.1:4173',
        'API_EXTERNAL_URL':'http://127.0.0.1:58481','GOTRUE_LOG_LEVEL':'warn'})
    storage_volume=TARGET+'-storage'
    if storage_volume not in run(['docker','volume','ls','--format','{{.Name}}']).decode().splitlines():
        run(['docker','volume','create','--label','swiftpress.task=srpc-closure',storage_volume])
    service('storage','public.ecr.aws/supabase/storage-api:v1.84.25',{
        'DATABASE_URL':db('supabase_storage_admin'),'POSTGREST_URL':'http://'+TARGET+'-rest:3000',
        'PGRST_JWT_SECRET':private['jwt_secret'],'AUTH_JWT_SECRET':private['jwt_secret'],
        'ANON_KEY':private['anon_key'],'SERVICE_KEY':private['service_key'],'DB_INSTALL_ROLES':'false',
        'STORAGE_BACKEND':'file','FILE_STORAGE_BACKEND_PATH':'/var/lib/storage','TENANT_ID':'stub',
        'REGION':'local','GLOBAL_S3_BUCKET':'stub','FILE_SIZE_LIMIT':'52428800','LOG_LEVEL':'warn'},
        mounts=[(storage_volume,'/var/lib/storage')])
    config={'_format_version':'2.1','services':[
        {'name':suffix,'url':'http://'+TARGET+'-'+suffix+':'+str(port),
         'routes':[{'name':suffix,'paths':[path],'strip_path':True}]}
        for suffix,port,path in [('auth',9999,'/auth/v1/'),('rest',3000,'/rest/v1/'),('storage',5000,'/storage/v1/')]]}
    config_path=PRIVATE.parent/'kong.json'
    config_path.write_text(json.dumps(config))
    service('kong','public.ecr.aws/supabase/kong:2.8.1',{
        'KONG_DATABASE':'off','KONG_DECLARATIVE_CONFIG':'/home/kong/config.json','KONG_PROXY_LISTEN':'0.0.0.0:8000',
        'KONG_ADMIN_LISTEN':'off','KONG_PROXY_ACCESS_LOG':'off'},'127.0.0.1:58481:8000',[(config_path,'/home/kong/config.json:ro')])
    service('validator','swiftpress-services-file-validator:latest',{
        'SUPABASE_URL':'http://'+TARGET+'-kong:8000','SUPABASE_SERVICE_ROLE_KEY':private['service_key'],
        'SWIFTPRESS_VALIDATOR_SHARED_SECRET':private['validator_secret'],'LIBREOFFICE_BINARY':'libreoffice',
        'SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED':'false' if '--legacy' in sys.argv else 'true',
        'SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED':'false' if '--legacy' in sys.argv else 'true',
        'SWIFTPRESS_DRAFT_UPLOAD_ORIGINS':'["http://127.0.0.1:4173"]'},'127.0.0.1:58491:8000',
        [(ROOT/'services/file-validator/app','/service/app:ro')])
    service('analyzer','swiftpress-srpc-analyzer-test:8754d8a',{
        'SUPABASE_URL':'http://'+TARGET+'-kong:8000','SUPABASE_SERVICE_ROLE_KEY':private['service_key'],
        'SWIFTPRESS_AFA_SHARED_SECRET':private['analyzer_secret'],'SWIFTPRESS_AFA_ENGINE_VERSION':'srpc-closure'},
        '127.0.0.1:58492:8000',[(ROOT/'services/file-analyzer/app','/service/app:ro')])
    (OUT/'runtime-services.json').write_text(json.dumps({'cached_images':True,'source_mounts':'read-only current source',
        'api':'http://127.0.0.1:58481','validator':'http://127.0.0.1:58491','analyzer':'http://127.0.0.1:58492',
        'broker_configured':False,'outbound_masquerading':False,
        'upload_mode':'legacy-compatible' if '--legacy' in sys.argv else 'managed-readiness-required'},indent=2))
    print('Owned local Auth/REST/Storage/validator/analyzer created; broker unconfigured')
