from decimal import Decimal
import fitz
import pytest
from app.models import AnalysisArtifact
from app.processors.colored_print_v8 import ColoredPrintV8Processor, ALGORITHM_VERSION, COMMERCIAL_TIER_POLICY, PIXEL_POLICY
from app.processors.colored_print_v7 import ColoredPrintV7Processor
from test_colored_print import context, pdf, solid_pixmap
from test_colored_v6 import tiers
from test_bw_v9 import tiers as bw_tiers
from test_mr02_policy_capability import setup_claim, claim


def analyze(content, tiers):
    return ColoredPrintV8Processor().process(context(tiers, 1), AnalysisArtifact(content=content, source="validated_original"))

@pytest.mark.parametrize("rgb",[(0,0,0),(1,0,0),(0,0,1),(0.04,0.08,0.1),(0.1,0.04,0.08),(0.04,0.04,0.044)])
def test_black_is_excluded_and_chromatic_text_survives(tiers,rgb):
    content=pdf([lambda p:p.insert_text((20,80),'Printed text',fontsize=30,color=rgb)])
    result=analyze(content,tiers)
    page=result.page_results[0];p=page['analysis_payload']
    if rgb==(0,0,0):
        assert p['commercial_pricing_mode']=='bw_text'
        assert page['colored_pricing_coverage_pct']==0
    else:
        assert p['commercial_pricing_mode']=='colored_visual'
        assert page['colored_pricing_coverage_pct']>0
    assert not page['has_graphic']
    old=ColoredPrintV7Processor().process(context(tiers,1),AnalysisArtifact(content=content,source='validated_original')).page_results[0]
    assert page['black_coverage_pct']==old['black_coverage_pct']
    assert page['colored_coverage_pct']==old['colored_coverage_pct']
    assert p['algorithm_version']==ALGORITHM_VERSION
    assert p['commercial_tier_policy']==COMMERCIAL_TIER_POLICY
    e=p['evidence']
    assert e['commercial_render_pixel_count']==e['exact_white_pixel_count']+e['pricing_qualifying_pixel_count']+e['excluded_native_near_black_text_pixel_count']
    assert e['commercial_content_pixel_count']==e['pricing_qualifying_pixel_count']
    assert e['commercial_pixel_policy']==PIXEL_POLICY

@pytest.mark.parametrize('rgb',[(0,0,0),(120,120,120),(30,90,160)])
def test_supported_raster_content_remains_counted_without_native_text_claim(tiers,rgb):
    content=pdf([lambda p:p.insert_image(fitz.Rect(0,0,60,400),pixmap=solid_pixmap(rgb))])
    p=analyze(content,tiers).page_results[0]['analysis_payload']
    assert p['commercial_pricing_mode']=='colored_visual'
    assert p['colored_pricing_coverage_pct']==pytest.approx(20,abs=.1)
    assert p['evidence']['native_text_line_count']==0

@pytest.mark.parametrize('paint',[lambda p:None,lambda p:p.insert_text((20,80),'Hidden navy',color=(0.04,0.08,0.1),render_mode=3),lambda p:(p.insert_text((20,80),'Covered navy',color=(0.04,0.08,0.1)),p.draw_rect(p.rect,color=None,fill=(1,1,1)))])
def test_nonvisible_content_is_not_coverage(tiers,paint):
    p=analyze(pdf([paint]),tiers).page_results[0]['analysis_payload']
    assert p['commercial_pricing_mode']=='blank'
    assert p['colored_pricing_coverage_pct']==0


def test_mixed_text_shapes_and_overlap_preserve_unique_graphic_union(tiers):
    def graphic(p):p.draw_rect(fitz.Rect(0,0,150,400),color=None,fill=(1,0,0))
    def mixed(p):
        graphic(p)
        p.insert_text((20,80),'Overlap',fontsize=30)
        p.insert_text((175,160),'Black',fontsize=20)
    a=analyze(pdf([graphic]),tiers).page_results[0]
    b=analyze(pdf([mixed]),tiers).page_results[0]
    assert a['colored_pricing_coverage_pct']==b['colored_pricing_coverage_pct']
    assert b['analysis_payload']['visual_surcharge_tier'] is None


def test_dark_chromatic_text_is_the_only_intended_commercial_delta(tiers):
    content=pdf([lambda p:p.insert_text((20,80),'Dark blue text',fontsize=30,color=(0.04,0.08,0.1))])
    old=ColoredPrintV7Processor().process(context(tiers,1),AnalysisArtifact(content=content,source='validated_original'))
    new=analyze(content,tiers)
    assert old.page_results[0]['colored_pricing_coverage_pct']==0
    assert new.page_results[0]['colored_pricing_coverage_pct']>0

@pytest.mark.parametrize('guest',[False,True])
def test_v8_policy_is_negotiated_for_both_owned_routes(settings,guest):
    subject,client,_=setup_claim(settings,guest=guest)
    client.responses['get_file_analyzer_colored_commercial_policy']=COMMERCIAL_TIER_POLICY
    assert claim(subject).colored_commercial_policy==COMMERCIAL_TIER_POLICY


def test_scanned_text_and_hidden_ocr_preserve_supported_rendered_content(tiers):
    source=fitz.open(stream=pdf([lambda p:p.insert_text((20,80),'Scanned text',fontsize=30)]),filetype='pdf')
    image=source[0].get_pixmap();source.close()
    def scan(p):
        p.insert_image(p.rect,pixmap=image)
        p.insert_text((20,80),'Hidden OCR text',fontsize=30,render_mode=3)
    p=analyze(pdf([scan]),tiers).page_results[0]['analysis_payload']
    assert p['commercial_pricing_mode']=='colored_visual'
    assert p['colored_pricing_coverage_pct']>0
    assert p['evidence']['native_text_line_count']==0


def test_tiny_visible_vector_is_not_blank_when_display_rounds_to_zero(tiers):
    p=analyze(pdf([lambda p:p.draw_rect(fitz.Rect(10,10,10.4,10.4),color=None,fill=(1,0,0))]),tiers).page_results[0]['analysis_payload']
    assert not p['is_blank']
    assert p['evidence']['commercial_content_pixel_count']>0
    assert p['commercial_pricing_mode']=='colored_visual'
