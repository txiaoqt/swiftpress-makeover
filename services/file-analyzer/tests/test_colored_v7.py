"""New-policy regression cases; frozen V5/V6 tests are unchanged."""
import fitz
import pytest
from app.models import AnalysisArtifact
from app.processors.colored_print_v7 import ColoredPrintV7Processor, ALGORITHM_VERSION
from app.processors.colored_print_v6 import ColoredPrintV6Processor
from app.processors.bw_print_v9 import BwPrintV9Processor
from test_colored_print import context, pdf, solid_pixmap
from test_colored_v6 import tiers
from test_bw_v9 import tiers as bw_tiers


def analyze(content, tiers, converted=False):
    claim = context(tiers, 1)
    if converted:
        claim = claim.model_copy(update={"extension": "docx"})
    return ColoredPrintV7Processor().process(claim, AnalysisArtifact(content=content, source="validated_preview" if converted else "validated_original"))


def test_text_only_reuses_v9_coverage_and_paragraph_gaps(tiers, bw_tiers):
    def text(page):
        page.insert_text((20, 45), "\n".join(["Ordinary black text in a paragraph"] * 8), fontsize=12, lineheight=2)
    content = pdf([text])
    result = analyze(content, tiers)
    payload = result.page_results[0]['analysis_payload']
    v9 = BwPrintV9Processor().process(context(bw_tiers, 1).model_copy(update={'service_code': 'bw_print'}), AnalysisArtifact(content=content, source='validated_original')).page_results[0]['analysis_payload']
    assert payload['commercial_pricing_mode'] == 'bw_text'
    assert payload['colored_pricing_coverage_pct'] == 0
    assert payload['commercial_coverage_pct'] == v9['commercial_coverage_pct']
    assert payload['evidence']['paragraph_gap_count'] == v9['evidence']['paragraph_gap_count']
    assert payload['evidence']['paragraph_gap_count'] > 0


@pytest.mark.parametrize('rgb', [(0,0,0),(120,120,120),(30,90,160)])
def test_photos_and_monochrome_images_use_colored_commerce(tiers, rgb):
    result = analyze(pdf([lambda p:p.insert_image(fitz.Rect(0,0,60,400),pixmap=solid_pixmap(rgb))]),tiers)
    p=result.page_results[0]['analysis_payload']
    assert p['commercial_pricing_mode']=='colored_visual'
    assert p['commercial_pricing_family']=='colored'
    assert p['colored_pricing_coverage_pct']==pytest.approx(20,abs=.1)
    assert p['visual_surcharge_tier'] is None


def test_mixed_text_does_not_raise_visual_tier_and_keeps_physical_coverage(tiers):
    def graphic(p): p.draw_rect(fitz.Rect(0,0,48,400),color=None,fill=(1,0,0))
    def mixed(p):
        graphic(p)
        for row in range(6): p.insert_text((70,60+row*45),'BLACK TEXT',fontsize=30)
    content=pdf([mixed])
    p=analyze(content,tiers).page_results[0]
    g=analyze(pdf([graphic]),tiers).page_results[0]
    assert p['colored_pricing_coverage_pct']==g['colored_pricing_coverage_pct']
    assert p['analysis_payload']['commercial_pricing_mode']=='colored_visual'
    old=ColoredPrintV6Processor().process(context(tiers,1),AnalysisArtifact(content=content,source='validated_original')).page_results[0]
    assert p['black_coverage_pct']==old['black_coverage_pct']
    assert p['colored_coverage_pct']==old['colored_coverage_pct']
    assert old['colored_pricing_coverage_pct']>p['colored_pricing_coverage_pct']


@pytest.mark.parametrize('paint', [lambda p:None,lambda p:p.insert_text((20,80),'Hidden OCR',render_mode=3),lambda p:(p.insert_text((20,80),'Covered text'),p.draw_rect(p.rect,color=None,fill=(1,1,1)))])
def test_blank_and_invisible_content(tiers,paint):
    p=analyze(pdf([paint]),tiers).page_results[0]['analysis_payload']
    assert p['commercial_pricing_mode']=='blank'
    assert p['colored_pricing_coverage_pct']==0


def test_colored_text_retained_and_overlap_counted_once(tiers):
    p=analyze(pdf([lambda p:p.insert_text((20,80),'Colored text',fontsize=30,color=(1,0,0))]),tiers).page_results[0]['analysis_payload']
    assert p['commercial_pricing_mode']=='colored_visual'
    assert p['colored_pricing_coverage_pct']>0
    def graphic(p): p.draw_rect(fitz.Rect(0,0,150,400),color=None,fill=(1,0,0))
    def overlay(p): graphic(p);p.insert_text((20,80),'Ink',fontsize=30)
    assert analyze(pdf([overlay]),tiers).page_results[0]['colored_pricing_coverage_pct']==analyze(pdf([graphic]),tiers).page_results[0]['colored_pricing_coverage_pct']


@pytest.mark.parametrize('rotation',[0,90,180,270])
def test_rotated_canonical_docx_path(tiers,rotation):
    d=fitz.open();p=d.new_page(width=300,height=400);p.insert_text((20,80),'Converted text',fontsize=20);p.set_rotation(rotation);content=d.tobytes();d.close()
    result=analyze(content,tiers,True)
    assert result.summary['algorithm_version']==ALGORITHM_VERSION
    assert result.summary['artifact_source']=='validated_preview'
    assert result.page_results[0]['analysis_payload']['commercial_pricing_mode']=='bw_text'


@pytest.mark.parametrize('coverage,code',[(17.29,'colored_minimum'),(17.30,'colored_quarter'),(26.73,'colored_quarter'),(26.74,'colored_medium'),(40.97,'colored_medium'),(40.98,'colored_whole')])
def test_visual_boundaries(coverage,code):
    from decimal import Decimal
    from app.processors.colored_print import colored_tier_code
    assert colored_tier_code(False,Decimal(str(coverage)))==code
