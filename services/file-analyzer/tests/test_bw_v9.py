from dataclasses import replace
from decimal import Decimal
from uuid import UUID

import fitz
import pytest

from app.models import AnalysisArtifact, AnalysisCancelled, CoverageTier
from app.processors import bw_print as v8
from app.processors import bw_print_v9 as v9
from test_bw_print import claim_context, logo_region, centered_header_seal


@pytest.fixture
def tiers():
    return [CoverageTier(coverage_tier_id=UUID(int=i + 1), tier_code=code,
                         display_name=code, trigger_type=trigger,
                         minimum_coverage_pct=low, maximum_coverage_pct=high)
            for i, (code, low, high, trigger) in enumerate([
                ('bw_blank', None, None, 'blank_content'),
                ('bw_minimum', 0, 25, 'percentage_range'),
                ('bw_quarter', 25.01, 50, 'percentage_range'),
                ('bw_half', 50.01, 75, 'percentage_range'),
                ('bw_whole', 75.01, 100, 'percentage_range')])]


def classified(tiers, *, count=0, visual=0, base=0, vectors=False):
    text = (v8.LayoutRegion(0, 0, base, 100),) * count
    image = (v8.ImageRegion(0, 0, visual, 100, 'ordinary', 300, 300, False, 0, 0, True),) if visual else ()
    vector = (v8.LayoutRegion(0, 0, base, 100),) if vectors else ()
    observation = v8.PageObservation(1, 100, 100, Decimal('7.25') if text or image or vector else Decimal(0),
        count * 50, image, printable_area=v8.LayoutRegion(0, 0, 100, 100),
        text_flow_regions=text, native_text_regions=text, vector_regions=vector,
        vector_region_count=len(vector), visible_vector_mark_count=len(vector))
    return v9.classify_observations([observation], [v9.NativeLines(text, (), count * 50)], tiers)[0]


@pytest.mark.parametrize('count,mode', [(0,'visual_only'),(1,'visual_only'),(4,'visual_only'),(5,'base_and_visual')])
def test_native_line_threshold(tiers, count, mode):
    result = classified(tiers, count=count, visual=20, base=10)
    payload = result['analysis_payload']
    assert payload['pricing_mode'] == mode
    assert payload['base_charge_applicable'] == (count >= 5)
    assert payload['native_text_line_count'] == count
    assert result['black_coverage_pct'] == 7.25


@pytest.mark.parametrize('count', [0,4])
def test_vectors_override_image_exception(tiers, count):
    payload = classified(tiers, count=count, visual=20, base=30, vectors=True)['analysis_payload']
    assert payload['pricing_mode'] == 'base_and_visual'
    assert payload['base_content_coverage_pct'] == 30
    assert payload['visual_content_union_pct'] == 20


@pytest.mark.parametrize('coverage,tier', [(8.57,None),(8.58,'QUARTER_VISUAL'),(13.29,'QUARTER_VISUAL'),
    (13.30,'MEDIUM_VISUAL'),(19.95,'MEDIUM_VISUAL'),(19.96,'WHOLE_VISUAL')])
def test_image_boundaries(tiers, coverage, tier):
    payload = classified(tiers, visual=coverage)['analysis_payload']
    assert payload['visual_content_union_pct'] == coverage
    assert payload['visual_surcharge_tier'] == tier
    assert payload['pricing_mode'] == ('visual_only' if tier else 'base_fallback_subthreshold_image')


@pytest.mark.parametrize('coverage,tier', [(20,'bw_minimum'),(20.01,'bw_quarter'),(35,'bw_quarter'),
    (35.01,'bw_half'),(50,'bw_half'),(50.01,'bw_whole'),(100,'bw_whole'),(.0001,'bw_minimum')])
def test_vector_base_boundaries_and_tiny_nonblank(tiers, coverage, tier):
    result = classified(tiers, base=coverage, vectors=True)
    assert result['coverage_tier_id'] == str(next(t.coverage_tier_id for t in tiers if t.tier_code==tier))
    assert not result['analysis_payload']['is_blank']
    assert result['analysis_payload']['pricing_mode'] == 'base_only'
    assert result['analysis_payload']['visual_content_union_pct'] == 0


def test_overlap_and_small_image_with_text(tiers):
    payload = classified(tiers, count=5, visual=8, base=40, vectors=True)['analysis_payload']
    assert payload['base_content_coverage_pct'] == 40
    assert payload['visual_content_union_pct'] == 8
    assert payload['pricing_mode'] == 'base_only'


def pdf_result(tiers, draw, source='validated_original'):
    with fitz.open() as document:
        page=document.new_page(width=300,height=400)
        draw(page)
        content=document.tobytes()
    claim = claim_context(tiers=tiers, page_count=1,
                          extension='docx' if source=='validated_preview' else 'pdf')
    artifact=AnalysisArtifact(content=content,source=source)
    return v9.BwPrintV9Processor().process(claim,artifact), v8.BwPrintProcessor().process(claim,artifact)


@pytest.mark.parametrize('draw', [lambda p: None, lambda p: p.insert_text((20,40),'   ')])
def test_real_blank(tiers, draw):
    new,old=pdf_result(tiers,draw)
    assert new.page_results[0]['analysis_payload']['pricing_mode']=='blank'
    assert new.page_results[0]['black_coverage_pct']==old.page_results[0]['black_coverage_pct']==0


@pytest.mark.parametrize('source', ['validated_original','validated_preview'])
@pytest.mark.parametrize('kind', ['text','graph','table','shape','diagram','icon'])
def test_canonical_native_pdf_and_physical_coverage(tiers, source, kind):
    def draw(page):
        if kind=='text': page.insert_text((20,40),'Native text: 123 symbols + punctuation!')
        elif kind=='table':
            for y in [40,60,80]: page.draw_line((20,y),(220,y))
        elif kind=='shape': page.draw_rect((20,40,180,100),fill=(0,0,0))
        elif kind=='icon': page.draw_circle((50,50),8,fill=(0,0,0))
        else: page.draw_polyline([(20,40),(120,90),(180,50)])
    new,old=pdf_result(tiers,draw,source)
    p=new.page_results[0]
    assert p['analysis_payload']['pricing_mode']=='base_only'
    assert p['analysis_payload']['visual_content_union_pct']==0
    assert p['black_coverage_pct']==old.page_results[0]['black_coverage_pct']
    assert new.summary['artifact_source']==source
    assert old.summary['algorithm_version']=='bw-printable-visual-v8'


@pytest.mark.parametrize('distance', [12,18,24])
def test_supported_paragraph_spacing(distance):
    with fitz.open() as document:
        page=document.new_page(width=300,height=400)
        page.insert_text((20,40), 'A continuous paragraph line with words\nAnother continuous paragraph line here',
                         fontsize=12,lineheight=distance/12)
        native=v9.native_lines(page)
        assert len(native.regions)==2
        # At single spacing line boxes overlap; union already includes that spacing.
        assert len(native.gaps)==(0 if distance==12 else 1)
        assert all(g.x1<=max(r.x1 for r in native.regions) for g in native.gaps)


@pytest.mark.parametrize('positions', [[(20,40),(20,150)],[(20,40),(170,60)],[(20,40),(20,250)]])
def test_separate_blocks_columns_and_excessive_gaps(positions):
    with fitz.open() as document:
        page=document.new_page(width=300,height=400)
        for pos in positions: page.insert_text(pos,'Separate content',fontsize=10)
        assert not v9.native_lines(page).gaps


def test_cancellation_and_invalid_page_identity(tiers):
    with fitz.open() as document:
        document.new_page()
        artifact=AnalysisArtifact(content=document.tobytes(),source='validated_original')
    def cancel(): raise AnalysisCancelled
    with pytest.raises(AnalysisCancelled):
        v9.BwPrintV9Processor().process(claim_context(tiers=tiers,page_count=1),artifact,cancel)
    with pytest.raises(v8.BwPrintProcessingError):
        v9.BwPrintV9Processor().process(claim_context(tiers=tiers,page_count=2),artifact)
    from app.orchestrator import WorkerStopping
    def stop(): raise WorkerStopping
    with pytest.raises(WorkerStopping):
        v9.BwPrintV9Processor().process(claim_context(tiers=tiers,page_count=1),artifact,stop)


@pytest.mark.parametrize('count,vector', [(0,False),(1,False),(4,False),(5,False),(0,True),(4,True)])
def test_real_raster_graph_has_image_semantics(tiers, count, vector):
    def draw(page):
        bitmap=fitz.Pixmap(fitz.csGRAY,fitz.IRect(0,0,40,40),False)
        bitmap.clear_with(0)
        page.insert_image((20,120,220,270),stream=bitmap.tobytes('png'))
        for i in range(count): page.insert_text((20,20+i*16),'A native line with enough characters for historical mixed composition',fontsize=8)
        if vector: page.draw_line((20,300),(220,300))
    new,old=pdf_result(tiers,draw)
    payload=new.page_results[0]['analysis_payload']
    assert payload['native_text_line_count']==count
    assert payload['pricing_mode']==('base_and_visual' if vector or count>=5 else 'visual_only')
    assert new.page_results[0]['black_coverage_pct']==old.page_results[0]['black_coverage_pct']


@pytest.mark.parametrize('characters,with_image', [(0,False),(0,True),(50,True),(250,True)])
def test_logo_composition_stays_independent_of_new_billing(tiers,characters,with_image):
    text=(v8.LayoutRegion(25,4,90,15),) if characters else ()
    images=(logo_region(),) + ((v8.ImageRegion(0,30,50,70,'image',400,300,False,0,0,True),) if with_image else ())
    observation=v8.PageObservation(1,100,100,Decimal('7.25'),characters,images,
        printable_area=v8.LayoutRegion(0,0,100,100),text_flow_regions=text,native_text_regions=text)
    old=v8.classify_observations([observation],tiers)[0]['analysis_payload']
    count=5 if characters>=250 else 1 if characters else 0
    native=v9.NativeLines(text*count,(),characters)
    new=v9.classify_observations([observation],[native],tiers)[0]['analysis_payload']
    assert new['logo_state']==old['logo_state']=='DETECTED'
    assert new['visual_only']==old['visual_only']
    assert new['logo_charge_applicable']==(not old['visual_only'])
    assert new['visual_content_union_pct']==(20 if with_image else 0)
    if not characters and not with_image: assert new['pricing_mode']=='base_fallback_logo_only'


def test_repeated_header_branding_is_still_confirmed(tiers):
    observations=[v8.PageObservation(i,100,100,Decimal('1'),0,(centered_header_seal(digest='same'),),
                                   printable_area=v8.LayoutRegion(0,0,100,100)) for i in (1,2)]
    pages=v9.classify_observations(observations,[v9.NativeLines((),(),0)]*2,tiers)
    assert all(p['analysis_payload']['logo_state']=='DETECTED' for p in pages)
    assert all(p['analysis_payload']['visual_content_union_pct']==0 for p in pages)


@pytest.mark.parametrize("trace_box", [
    (0, 0, 10, 10), (10, 0, 20, 10), (9.99, 0, 20, 10),
    (1, 1, 1, 5), (1, 5, 5, 1), tuple(fitz.INFINITE_RECT()),
])
def test_native_span_overlap_matches_pymupdf(trace_box):
    class Page:
        rect = fitz.Rect(0, 0, 100, 100)
        rotation = 0

        def get_texttrace(self):
            return [{"bbox": trace_box, "seqno": 0}]

        def get_text(self, _):
            span = dict(text="abc", size=10, font="test", origin=(0, 9), bbox=(0, 0, 10, 10))
            return {"blocks": [{"type": 0, "lines": [{"bbox": span["bbox"], "spans": [span]}]}]}

    expected = fitz.Rect(0, 0, 10, 10).intersects(fitz.Rect(trace_box))
    assert v9.native_lines(Page()).characters == (3 if expected else 0)


def test_nonprinting_text_is_excluded(tiers):
    result,_=pdf_result(tiers,lambda p: p.insert_text((20,40),'Hidden text',render_mode=3))
    assert result.page_results[0]['analysis_payload']['native_text_line_count']==0
    assert result.page_results[0]['analysis_payload']['pricing_mode']=='blank'
    assert result.page_results[0]['analysis_payload']['is_blank'] is True


@pytest.mark.parametrize('coverage,code', [(0,'bw_minimum'),(20,'bw_minimum'),(20.01,'bw_quarter'),
    (35,'bw_quarter'),(35.01,'bw_half'),(50,'bw_half'),(50.01,'bw_whole'),(100,'bw_whole')])
def test_explicit_commercial_policy(tiers, coverage, code):
    assert v9.classify_commercial_tier(Decimal(str(coverage)),tiers,is_blank=False).tier_code == code
    assert v9.classify_commercial_tier(Decimal(0),tiers,is_blank=True).tier_code == 'bw_blank'


@pytest.mark.parametrize('coverage', [Decimal('20.001'),Decimal('-1'),Decimal('101'),Decimal('NaN')])
def test_reject_unquantized_commercial_coverage(tiers,coverage):
    with pytest.raises(v8.BwPrintProcessingError):
        v9.classify_commercial_tier(coverage,tiers,is_blank=False)


@pytest.mark.parametrize('coverage,new_code,old_code', [(14.14,'bw_minimum','bw_minimum'),
    (28.41,'bw_quarter','bw_quarter'),(42.68,'bw_half','bw_quarter'),(56.92,'bw_whole','bw_half')])
def test_acceptance_coverages_and_frozen_v8(tiers,coverage,new_code,old_code):
    result=classified(tiers,base=coverage,vectors=True)
    assert result['analysis_payload']['commercial_coverage_pct']==coverage
    assert result['analysis_payload']['commercial_tier_policy']==v9.COMMERCIAL_TIER_POLICY
    assert result['coverage_tier_id']==str(next(t.coverage_tier_id for t in tiers if t.tier_code==new_code))
    assert v8.classify_base_tier(Decimal(str(coverage)),tiers,visual_only=False).tier_code==old_code
