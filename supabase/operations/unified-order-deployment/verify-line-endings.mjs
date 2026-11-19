// Focused catalog fixture only. Does not simulate a full application database or migration ledger.
import fs from 'node:fs';import assert from 'node:assert/strict';import {spawnSync} from 'node:child_process';import {createHash} from 'node:crypto';
const base='node_modules/.cache/unified-order-acceptance-20261115',out=base+'/deployment-first-20261120',container='swiftpress-deployment-guard-catalog-20261120-v3';
assert.deepEqual(process.argv.slice(2),['--new-owned-catalog-fixture']);
const rows=JSON.parse(fs.readFileSync(out+'/hosted-guard-predecessors.json')),source=fs.readFileSync(new URL('./01_exact_predecessor_line_endings.sql',import.meta.url),'utf8');
const result={started:new Date().toISOString(),scope:'Independent catalog/representation/security fixture, NOT full309 replay or application QA',checks:[],complete:false};
const ident=s=>'"'+s.replaceAll('"','""')+'"';
function call(args,input){return spawnSync('docker',args,{input,encoding:'utf8',windowsHide:true,timeout:90000,maxBuffer:8e6})}
function run(args,input){const r=call(args,input);assert.equal(r.status,0,(r.stderr??'').slice(-1200));return r.stdout.trim()}
const sql=(s,user='supabase_admin')=>run(['exec','-i',container,'psql','-U',user,'-d','postgres','-X','-qAt','-v','ON_ERROR_STOP=1','-f','-'],s);
const invoke=(s,user='postgres')=>call(['exec','-i',container,'psql','-U',user,'-d','postgres','-X','-qAt','-v','ON_ERROR_STOP=1','-f','-'],s);
const note=(name,detail={})=>{result.checks.push({name,pass:true,...detail});fs.writeFileSync(out+'/guard-catalog-tests-v3.json',JSON.stringify(result,null,2))};
const hashes=()=>JSON.parse(sql("SELECT json_agg(json_build_object('name',oid::regprocedure::text,'hash',md5(pg_get_functiondef(oid))) ORDER BY oid::regprocedure::text) FROM pg_proc WHERE pronamespace='public'::regnamespace;"));
assert.equal(spawnSync('docker',['inspect','--type','container',container],{windowsHide:true,stdio:'ignore'}).status,1,'Use a new owned fixture; never reset an existing container');
try{
 run(['run','-d','--pull','never','--name',container,'--label','swiftpress.task=deployment-guard-catalog-20261120','--network','none','--memory','384m','--user','postgres','--entrypoint','sh','public.ecr.aws/supabase/postgres:17.6.1.165','-c',"initdb -D /tmp/catalog-data -U supabase_admin --auth-local=trust --auth-host=scram-sha-256 >/tmp/init.log && exec postgres -D /tmp/catalog-data -c listen_addresses=''"]);
 let ready=false;for(let i=0;i<80;i++){if(call(['exec',container,'pg_isready','-U','supabase_admin']).status===0){ready=true;break}await new Promise(r=>setTimeout(r,250))}assert.ok(ready,'Bounded fixture startup');
 const roles=new Set(['postgres','anon','authenticated','service_role',...rows.map(r=>r.owner)]);for(const r of rows)for(const a of r.metadata.proacl)roles.add(a.split('=')[0]);
 let setup="CREATE ROLE postgres LOGIN CREATEROLE NOINHERIT NOSUPERUSER;ALTER DATABASE postgres OWNER TO postgres;REVOKE CREATE ON SCHEMA public FROM PUBLIC;SET check_function_bodies=off;\n";
 for(const role of roles)if(role!=='postgres')setup+='CREATE ROLE '+ident(role)+' NOLOGIN NOINHERIT;\n';
 setup+='GRANT USAGE ON SCHEMA public TO '+[...roles].map(ident).join(',')+';\n';
 for(const owner of new Set(rows.map(r=>r.owner)))setup+=`GRANT ${ident(owner)} TO postgres WITH ADMIN TRUE,INHERIT FALSE,SET FALSE GRANTED BY supabase_admin;\n`;
 for(const r of rows){setup+=r.definition+';\nALTER FUNCTION public.'+r.signature+' OWNER TO '+ident(r.owner)+';\nREVOKE ALL ON FUNCTION public.'+r.signature+' FROM PUBLIC;\n';for(const acl of r.metadata.proacl)setup+='GRANT EXECUTE ON FUNCTION public.'+r.signature+' TO '+ident(acl.split('=')[0])+';\n';}
 sql(setup);const before=hashes();assert.deepEqual(before.map(x=>x.hash).sort(),rows.map(r=>r.raw).sort());note('four_actual_hosted_raw_predecessors_reconstructed');
 let r=invoke('SET ROLE authenticated;\n'+source,'supabase_admin');assert.notEqual(r.status,0);assert.match(r.stderr,/authorized postgres installer/);assert.deepEqual(hashes(),before);note('unauthorized_installer_rejected_without_changes');
 // An otherwise plausible but unapproved body must fail before any normalization.
 sql("CREATE OR REPLACE FUNCTION public.current_profile_id() RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO pg_catalog AS 'SELECT NULL::uuid';");
 const changed=hashes();r=invoke(source);assert.notEqual(r.status,0);assert.match(r.stderr,/Exact deployment predecessor/);assert.deepEqual(hashes(),changed);note('unknown_body_rejected_atomically');
 sql('SET check_function_bodies=off;'+rows.find(r=>r.signature==='current_profile_id()').definition);
 sql('GRANT EXECUTE ON FUNCTION public.validate_service_file_limit() TO authenticated;');const changedAcl=hashes();r=invoke(source);assert.notEqual(r.status,0);assert.match(r.stderr,/Exact deployment predecessor/);assert.deepEqual(hashes(),changedAcl);sql('REVOKE EXECUTE ON FUNCTION public.validate_service_file_limit() FROM authenticated;');note('unexpected_acl_rejected_without_body_changes');
 const prefix='SET check_function_bodies=off;\n';
 r=invoke(prefix+source.replace(/COMMIT;\s*$/,'ROLLBACK;'));assert.equal(r.status,0,r.stderr);assert.deepEqual(hashes(),before);note('transaction_rollback_restores_all_four_exact_raw_definitions');
 r=invoke(prefix+source);assert.equal(r.status,0,r.stderr);const after=hashes();assert.deepEqual(after.map(x=>x.hash).sort(),rows.map(r=>r.lf).sort());note('committed_definitions_match_unchanged184000_and185000_expected_hashes');
 r=invoke(prefix+source);assert.equal(r.status,0,r.stderr);assert.deepEqual(hashes(),after);note('already_exact_predecessors_safe_noop_security_guards_preserved');
 result.complete=true;result.sourceSha256=createHash('sha256').update(source).digest('hex');result.ended=new Date().toISOString();
}catch(e){result.error=e.message;process.exitCode=1}
finally{const r=call(['stop','--time','10',container]);result.fixtureStopped=r.status===0;fs.writeFileSync(out+'/guard-catalog-tests-v3.json',JSON.stringify(result,null,2));console.log(JSON.stringify(result));}
