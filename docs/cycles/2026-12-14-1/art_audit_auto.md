# 自动审图报告（audit_art.py，2026-12-14 11:34）

- 范围：cards, standees，共 176 张
- 文字检测：OCR=本机未装（easyocr / pytesseract 均无）；看图=minimax:MiniMax-M4
- 基准：牌面 `berry.png`，立牌 `standee_gear_cog.png`
- 判定：有文字或东方风格 → 不合格；综合分 = 0.6×画风分/10 + 0.4×直方图分，< 0.45 → 不合格。直方图分 < 0.25 只标「配色偏离」不单独判死。
- 结果：**不合格 131**，合格 45，未审 0
- 不合格原因分布：有文字 35，东方风格 12，仅综合分不及格 90（可重叠）
  - cards：不合格 53 / 88
  - standees：不合格 78 / 88

## 不合格

| 图 | 种类 | 综合分 | 画风分 | 直方图 | 原因 | 模型描述 |
|---|---|---|---|---|---|---|
| mirror_phantom | cards | 0.09 | 1 | 0.07 | 综合分 0.09 < 0.45（photorealistic digital art、写实/3D） | A high-key, softly lit photorealistic digital scene with a frosted white tree, billowing clouds, and a mirrorlike snowy surface. |
| forge_coal | cards | 0.09 | 1 | 0.07 | 综合分 0.09 < 0.45（photorealistic digital render、写实/3D） | A dark, photorealistic digital rendering of glowing coals and sparks with volumetric fire effects and high-contrast lighting. |
| star_comet | cards | 0.11 | 1 | 0.11 | 综合分 0.11 < 0.45（digital particle render、写实/3D） | A luminous, photorealistic digital particle rendering of a golden celestial trail against a deep-blue starfield. |
| forge_furnace | cards | 0.11 | 1 | 0.12 | 综合分 0.11 < 0.45（dark fantasy digital painting、写实/3D） | A highly rendered dark-fantasy digital painting with realistic fire, volumetric lighting, deep shadows and detailed architectural ruins. |
| forge_anvil | cards | 0.12 | 1 | 0.14 | 综合分 0.12 < 0.45（photorealistic digital painting、写实/3D） | A cinematic, realistically rendered fantasy scene with dramatic fire, deep shadows, and painterly atmospheric effects. |
| forge_kindle | cards | 0.12 | 1 | 0.14 | 综合分 0.12 < 0.45（photography、写实/3D） | A high-contrast, photorealistic image of flames and sparks against a black background. |
| forge_bellows | cards | 0.12 | 1 | 0.15 | 综合分 0.12 < 0.45（photorealistic 3D render、写实/3D） | A dark, photorealistic 3D-rendered scene with metallic textures, dramatic firelight, and heavy chiaroscuro. |
| forge_altar | cards | 0.13 | 1 | 0.18 | 综合分 0.13 < 0.45（realistic fantasy digital painting、写实/3D） | A dark, realistic fantasy digital painting with dramatic fiery lighting, atmospheric glow, and textured architectural forms. |
| forge_ash | cards | 0.13 | 1 | 0.18 | 综合分 0.13 < 0.45（photorealistic digital painting、写实/3D） | A dramatic photorealistic digital painting with deep chiaroscuro, luminous fire, glowing embers, and dense atmospheric texture. |
| standee_mirror_silver | standees | 0.14 | 1 | 0.19 | 综合分 0.14 < 0.45（photorealistic 3D render、写实/3D） | A photorealistic, softly rendered silver hand mirror with ornate Rococo relief and a photographic sky-and-tree reflection. |
| forge_ember | cards | 0.14 | 1 | 0.20 | 综合分 0.14 < 0.45（photorealistic digital painting、写实/3D） | A dark, realistic digital painting of glowing fire, billowing smoke, and drifting embers with volumetric lighting. |
| bridge_starfire | cards | 0.14 | 1 | 0.20 | 综合分 0.14 < 0.45（realistic digital painting、写实/3D） | A highly detailed, volumetric digital painting of a fiery eruption with realistic smoke, sparks, and dramatic chiaroscuro. |
| standee_mirror_twin | standees | 0.15 | 1 | 0.21 | 综合分 0.15 < 0.45（photographic sculpture、写实/3D） | The candidate resembles a softly lit photograph or 3D render of fragmented pale stone sculpture, with smooth volumetric shading and little illustrative linework. |
| standee_mirror_phantom | standees | 0.16 | 1 | 0.24 | 综合分 0.16 < 0.45（flat digital gouache illustration） | A sparse, flat digital gouache illustration with pastel silhouettes, soft grain, and minimal shading. |
| standee_mirror_kaleido | standees | 0.17 | 2 | 0.12 | 综合分 0.17 < 0.45（flat decorative ornament） | A flat, kaleidoscopic ornament with layered cut-paper-like shapes and subtle grain texture. |
| bridge_mint | cards | 0.17 | 2 | 0.14 | 综合分 0.17 < 0.45（dark fantasy digital painting、写实/3D） | A dark, atmospheric fantasy painting with realistic chiaroscuro, glowing firelight, and heavily textured digital brushwork. |
| seal_chain | cards | 0.18 | 1 | 0.29 | 综合分 0.18 < 0.45（stained glass、写实/3D） | A luminous stained-glass digital illustration with heavy black leading, saturated galaxy textures, and realistically shaded 3D-like chainwork. |
| seal_rune | cards | 0.18 | 2 | 0.15 | 有文字/伪文字（carved glyph-like symbols on the monolith's front face）；综合分 0.18 < 0.45（3D-rendered stained glass、写实/3D） | A volumetric digital fantasy illustration of a weathered stone monolith with glowing seams against a stained-glass-like backdrop. |
| seal_thunder | cards | 0.18 | 2 | 0.15 | 有文字/伪文字（small embossed circular pseudo-glyph on the front of the wooden pedestal）；综合分 0.18 < 0.45（stained glass、写实/3D） | A stained-glass illustration with heavy black leading, mottled jewel-tone panes, and a comparatively dimensional, realistically shaded central object. |
| forge_phoenix | cards | 0.18 | 2 | 0.16 | 东方风格；综合分 0.18 < 0.45（realistic digital painting、写实/3D） | A highly detailed, realistically shaded digital painting with a sculptural, ember-filled finish. |
| standee_mirror_echo | standees | 0.18 | 1 | 0.31 | 综合分 0.18 < 0.45（flat vector illustration） | A minimal abstract vector emblem with flat shapes, simple gradients, and rough digital edges. |
| standee_gear_rivet | standees | 0.19 | 3 | 0.02 | 综合分 0.19 < 0.45（watercolor-style digital painting、写实/3D） | A dark, realistically modeled object rendered with soft painterly detail against a loose blue-grey watercolor wash. |
| seal_box | cards | 0.19 | 2 | 0.18 | 综合分 0.19 < 0.45（stained glass、写实/3D） | A glossy, dimensional digital painting with a 3D-rendered ornate chest against a luminous stained-glass backdrop. |
| standee_forge_coal | standees | 0.20 | 2 | 0.19 | 综合分 0.20 < 0.45（3D-rendered digital illustration、写实/3D） | A semi-realistic digital rendering of dark rocks with stylized painterly flames and 3D-like shading rather than antique engraved linework. |
| seal_break | cards | 0.20 | 1 | 0.34 | 综合分 0.20 < 0.45（stained glass、写实/3D） | A luminous, digitally rendered stained-glass design with heavy black leading, textured jewel-toned panes, and a radiant central burst. |
| standee_seal_chain | standees | 0.20 | 1 | 0.35 | 综合分 0.20 < 0.45（stained glass） | A stylized stained-glass emblem with heavy black leading, luminous textured color panes, and a central horse silhouette. |
| mirror_glass | cards | 0.20 | 2 | 0.21 | 综合分 0.20 < 0.45（photographic 3D render、写实/3D） | A photorealistic sky photograph paired with a polished 3D-rendered gold circular frame and stand. |
| standee_berry | standees | 0.20 | 2 | 0.21 | 综合分 0.20 < 0.45（stencil print） | A flat, simplified stencil-like botanical illustration with solid muted colors, white contour lines, and speckled print texture. |
| standee_forge_anvil | standees | 0.20 | 2 | 0.21 | 综合分 0.20 < 0.45（photograph、写实/3D） | The candidate is a high-contrast photorealistic image with deep black shadows, metallic surfaces, and a vivid orange heat glow. |
| standee_mirror_glass | standees | 0.21 | 2 | 0.22 | 综合分 0.21 < 0.45（photographic composite、写实/3D） | A photorealistic silver tabletop mirror with a composited sky-and-cloud reflection. |
| mirror_echo | cards | 0.21 | 2 | 0.22 | 综合分 0.21 < 0.45（digital painting、写实/3D） | A softly rendered, volumetric digital painting with realistic foliage, clouds, smooth gradients, and a polished reflective finish. |
| seal_hoard | cards | 0.21 | 2 | 0.22 | 综合分 0.21 < 0.45（stained glass） | A saturated stained-glass illustration with heavy black leading, bold graphic outlines, and textured shading. |
| standee_seal_rune | standees | 0.21 | 1 | 0.37 | 综合分 0.21 < 0.45（stained glass、写实/3D） | A photorealistic 3D-rendered stone sculpture with glossy stained-glass inlays, rough mineral textures, and realistic moss. |
| standee_forge_ember | standees | 0.21 | 1 | 0.38 | 综合分 0.21 < 0.45（photographic cutout、写实/3D） | A photorealistic cutout of a vivid flame rising from dark coals, with none of the reference's engraved linework or antique print texture. |
| standee_forge_kindle | standees | 0.21 | 2 | 0.23 | 综合分 0.21 < 0.45（watercolor） | A loose, fluid watercolor-like rendering with marbled orange-red contours and soft, bleeding washes. |
| seal_ward | cards | 0.22 | 2 | 0.24 | 有文字/伪文字（cross-like pseudo-glyph on the top-center clasp）；综合分 0.22 < 0.45（stained glass） | A digitally rendered stained-glass composition with heavy black leading, luminous mottled panes, and an ornate metallic pendant. |
| mirror_kaleido | cards | 0.22 | 2 | 0.25 | 综合分 0.22 < 0.45（3D render、写实/3D） | A softly lit surreal 3D render with photorealistic clouds, water, and a matte textured sphere. |
| standee_fruit | standees | 0.22 | 2 | 0.25 | 综合分 0.22 < 0.45（flat gouache/screen-print illustration） | A flat, mid-century botanical illustration with simplified shapes, sparse linework, and lightly speckled print texture. |
| standee_forge_ash | standees | 0.22 | 2 | 0.26 | 综合分 0.22 < 0.45（grainy silhouette） | A minimal, flat black vase silhouette topped by a grainy red leaf-like form, with little internal linework or modeled shading. |
| mirror_twin | cards | 0.23 | 1 | 0.41 | 综合分 0.23 < 0.45（3D render、写实/3D） | A smooth, photorealistic 3D rendering of classical statues against a softly rendered cloudscape. |
| standee_star_comet | standees | 0.23 | 2 | 0.27 | 东方风格；综合分 0.23 < 0.45（watercolor illustration） | A textured watercolor-and-ink fantasy illustration with deep indigo washes, gold filigree, and Japanese wave-like white contours. |
| standee_seal_hoard | standees | 0.23 | 2 | 0.27 | 综合分 0.23 < 0.45（stained-glass fantasy cartoon） | A bold digital fantasy cartoon with heavy black outlines, cel-like shading, and jewel-toned stained-glass panels. |
| standee_star_tide | standees | 0.23 | 2 | 0.27 | 综合分 0.23 < 0.45（engraved print illustration） | A flat, antique engraving-like illustration with fine linework, stippled textures, and a decorative printed border. |
| standee_bridge_starfire | standees | 0.23 | 2 | 0.28 | 综合分 0.23 < 0.45（watercolor cartoon illustration） | A loose watercolor-and-ink cartoon with broad outlines, translucent washes, and simplified shading. |
| standee_curl | standees | 0.24 | 2 | 0.31 | 综合分 0.24 < 0.45（watercolor） | A flat, minimally shaded watercolor botanical illustration with soft pigment texture and simplified organic forms. |
| standee_leaf | standees | 0.24 | 2 | 0.31 | 综合分 0.24 < 0.45（flat vector illustration） | A simplified flat-color vector leaf with clean dark vein lines and lightly textured color fields. |
| star_dial | cards | 0.24 | 3 | 0.16 | 有文字/伪文字（tiny pseudo-lettering around the circular ring atop the column）；综合分 0.24 < 0.45（engraving） | An antique-style celestial engraving with fine etched hatching, ornate gold linework, and distressed print texture. |
| standee_bridge_mint | standees | 0.25 | 3 | 0.17 | 有文字/伪文字（tiny white signature-like mark at the bottom right）；综合分 0.25 < 0.45（digital fantasy painting、写实/3D） | A saturated digital fantasy painting with bold dark contours, luminous fire, and dense, thick-painted rendering. |
| standee_bridge_mirrorforge | standees | 0.25 | 2 | 0.32 | 综合分 0.25 < 0.45（surreal digital rendering、写实/3D） | A surreal, softly airbrushed digital rendering with crisp outlines, glossy reflections, and realistic volumetric clouds. |
| standee_oak | standees | 0.25 | 2 | 0.33 | 综合分 0.25 < 0.45（flat vector illustration） | A simplified flat digital illustration with solid organic shapes, a dark stylized trunk, and sparse decorative texture marks. |
| standee_seal_thunder | standees | 0.25 | 3 | 0.18 | 综合分 0.25 < 0.45（stained glass） | A bold ink-outlined stained-glass illustration with rough painterly textures and jewel-toned panes. |
| standee_burl | standees | 0.26 | 2 | 0.35 | 综合分 0.26 < 0.45（flat cut-paper/screenprint illustration） | A flat, rough-edged cut-paper or screenprint-style illustration with simple color fields and minimal shading. |
| standee_mirror_prism | standees | 0.26 | 1 | 0.50 | 综合分 0.26 < 0.45（photorealistic 3D render、写实/3D） | The candidate is a glossy photorealistic rendering of a faceted crystal on a brushed brass base, with no antique illustrative linework. |
| standee_forge_bellows | standees | 0.26 | 3 | 0.20 | 综合分 0.26 < 0.45（flat screen-print illustration） | A bold flat-color, print-textured illustration with a black silhouette cauldron and painterly red-orange flames. |
| standee_stem | standees | 0.26 | 2 | 0.36 | 综合分 0.26 < 0.45（flat vector illustration） | The candidate is a minimalist flat-color botanical illustration with simplified shapes, subtle paper-like texture, and almost no modeled shading or engraved linework. |
| standee_dead | standees | 0.27 | 2 | 0.37 | 综合分 0.27 < 0.45（flat botanical vector illustration） | A simplified flat botanical illustration with clean shapes, minimal shading, light speckling, and a cut-paper-like finish. |
| bridge_mirrorforge | cards | 0.27 | 2 | 0.37 | 综合分 0.27 < 0.45（photorealistic 3D-rendered collage、写实/3D） | A surreal digital collage with softly rendered volumetric clouds, a realistic flame, architectural geometry, and a mirror-like water reflection. |
| standee_side | standees | 0.27 | 2 | 0.37 | 综合分 0.27 < 0.45（flat vector botanical illustration） | A flat, simplified botanical vector illustration with solid dark stems, orange leaves, and crisp pale outlines. |
| standee_forge_phoenix | standees | 0.27 | 3 | 0.23 | 综合分 0.27 < 0.45（digital painting） | A polished digital painting of a feather with smooth gradients, saturated color, and stylized highlights rather than antique engraved linework. |
| standee_mirror_myriad | standees | 0.27 | 3 | 0.23 | 综合分 0.27 < 0.45（3D-rendered paper sculpture、写实/3D） | A clean 3D-rendered paper form with smooth blue-gray gradients, paired with a small, loosely painted vintage avenue vignette. |
| seal_wax | cards | 0.27 | 2 | 0.38 | 综合分 0.27 < 0.45（stained glass、写实/3D） | A glossy, dimensional still life rendered with realistic paint and a dark stained-glass mosaic background. |
| standee_fork | standees | 0.28 | 2 | 0.40 | 综合分 0.28 < 0.45（distressed flat vector graphic） | A flat, geometric vector-like illustration with distressed print texture and minimal shading. |
| standee_star_moon | standees | 0.28 | 2 | 0.41 | 综合分 0.28 < 0.45（photographic collage、写实/3D） | A photographic, realistically textured moon is paired with a flat dark-blue silhouette of a classical column, with little drawn linework or antique engraving. |
| standee_bridge_spiritfruit | standees | 0.29 | 2 | 0.42 | 东方风格；综合分 0.29 < 0.45（3D-rendered paper-cut illustration、写实/3D） | A polished 3D decorative illustration with faux-gold relief, paper-like textures, and stylized Japanese cloud motifs. |
| standee_bud | standees | 0.29 | 2 | 0.42 | 综合分 0.29 < 0.45（flat vector/cut-paper illustration） | A simplified flat-color botanical illustration with angular cut-paper shapes, subtle grain, and minimal shading. |
| standee_rot | standees | 0.29 | 2 | 0.42 | 综合分 0.29 < 0.45（flat cut-paper illustration） | The candidate uses simplified flat shapes, limited colors, hard-edged shadows, and light grain in a cut-paper or screen-print-like manner. |
| curse_debt | cards | 0.29 | 2 | 0.43 | 有文字/伪文字（tiny embossed markings on the coin）；综合分 0.29 < 0.45（photorealistic still-life collage、写实/3D） | A photorealistic antique still life with a textured iron ball, chain, torn paper, coin, and ornate gold filigree backdrop. |
| standee_seal_wax | standees | 0.29 | 2 | 0.43 | 综合分 0.29 < 0.45（enamel pin、写实/3D） | A glossy enamel-pin rendering with raised dark outlines, simplified color fields, and speckled metallic texture. |
| coin_vault | cards | 0.30 | 2 | 0.44 | 有文字/伪文字（pseudo-text glyphs around the central circular dial）；综合分 0.30 < 0.45（3D-rendered metallic relief、写实/3D） | An ornate, glossy 3D-rendered metallic relief with embossed filigree and a jewel-green dial. |
| standee_seal_break | standees | 0.30 | 2 | 0.45 | 综合分 0.30 < 0.45（stained glass） | A bold stained-glass-like cartoon rendering with heavy black leading, angular forms, and mottled jewel-toned color fields. |
| standee_flower | standees | 0.30 | 2 | 0.46 | 综合分 0.30 < 0.45（flat vector-like illustration） | A simplified flat botanical graphic with solid orange petals, dark textured foliage, sparse scratchy hatching, and minimal shading. |
| mirror_silver | cards | 0.30 | 3 | 0.31 | 综合分 0.30 < 0.45（vintage engraving collage） | A whimsical vintage-engraving collage with ornate linework, softly painted clouds, and flat outlined accents. |
| standee_star_sand | standees | 0.30 | 3 | 0.31 | 综合分 0.30 < 0.45（flat vector illustration） | A flat, screen-print-like illustration with bold navy contours, limited cream-and-gold color, and speckled grain. |
| mirror_prism | cards | 0.30 | 3 | 0.31 | 综合分 0.30 < 0.45（3D-rendered digital illustration、写实/3D） | A softly painted, semi-realistic 3D-style scene with volumetric clouds, smooth gradients and a realistically shaded metallic chalice. |
| standee_nectar | standees | 0.31 | 3 | 0.32 | 综合分 0.31 < 0.45（flat vector illustration） | A flat, modern botanical illustration with cut-paper-like shapes, sparse line details, and subtle grain. |
| standee_star_chart | standees | 0.31 | 1 | 0.62 | 综合分 0.31 < 0.45（photorealistic 3D product render、写实/3D） | A glossy photorealistic render of a brass-mounted globe with smooth metallic shading and reflective surfaces. |
| mirror_myriad | cards | 0.32 | 5 | 0.04 | 综合分 0.32 < 0.45（watercolor landscape） | A minimalist surrealist watercolor-and-ink illustration with thin outlines, pale atmospheric washes, and softly textured flat forms. |
| mirror_frame | cards | 0.33 | 3 | 0.38 | 综合分 0.33 < 0.45（3D-rendered digital illustration、写实/3D） | A pastel digital illustration combining softly modeled clouds with finely shaded, engraving-like rococo architecture and a distressed print finish. |
| standee_pod | standees | 0.33 | 3 | 0.38 | 综合分 0.33 < 0.45（flat cut-paper illustration） | The candidate is a flat, textured cut-paper or gouache-like botanical illustration with simplified shapes and minimal shading. |
| standee_twinvine | standees | 0.33 | 2 | 0.53 | 综合分 0.33 < 0.45（flat vector illustration） | A flat vector-style botanical silhouette with solid-color shapes, sparse line accents, and minimal shading. |
| standee_star_retro | standees | 0.33 | 4 | 0.23 | 综合分 0.33 < 0.45（minimalist gold-line digital illustration） | A minimalist celestial diagram on a grainy dark-blue disc, using fine gold linework, soft painted tonal bands, and a thin metallic rim. |
| standee_bridge_sealcoin | standees | 0.34 | 4 | 0.24 | 有文字/伪文字（pseudo-glyph-like motifs inside the oval and circular medallions on the chest front）；东方风格；综合分 0.34 < 0.45（bold inked digital illustration） | The candidate is a saturated, bold-outlined digital illustration with painterly shading, ornate gold filigree, and stylized highlights. |
| standee_coin_ledger | standees | 0.34 | 1 | 0.69 | 有文字/伪文字（gold pseudo-text glyphs across both open book pages）；综合分 0.34 < 0.45（3D render、写实/3D） | A glossy photorealistic 3D render of a reflective gold balance scale standing on an open book. |
| standee_moss | standees | 0.34 | 2 | 0.55 | 综合分 0.34 < 0.45（flat gouache collage） | A modern flat botanical collage with simplified silhouettes, muted color fields, and subtle speckled texture. |
| standee_forge_altar | standees | 0.34 | 3 | 0.40 | 综合分 0.34 < 0.45（digital painting） | A loose digital painting with soft blended flames, simplified forms, and a dark, blocky brazier. |
| standee_gear_shaft | standees | 0.35 | 3 | 0.42 | 综合分 0.35 < 0.45（photorealistic 3D render、写实/3D） | A realistic 3D-rendered mechanical object with metallic textures, crisp edges and minimal illustrated linework. |
| coin_pawn | cards | 0.35 | 3 | 0.42 | 综合分 0.35 < 0.45（ornate metallic digital illustration） | An ornate digital illustration with dimensional gold forms, dark mottled texture, and elaborate baroque filigree. |
| standee_coin_contract | standees | 0.35 | 3 | 0.43 | 有文字/伪文字（pseudo-text glyphs along the top and bottom cover borders and on the spine）；综合分 0.35 < 0.45（3D render、写实/3D） | A photorealistic 3D-rendered ornate leather book with glossy gold-foil embossing and realistic material shading. |
| coin_partner | cards | 0.36 | 3 | 0.44 | 有文字/伪文字（large embossed “B” on the central medallion）；综合分 0.36 < 0.45（3D-rendered ornamental illustration、写实/3D） | The candidate is a polished baroque-style digital illustration with metallic gold filigree, embossed relief effects and softly modeled hands. |
| standee_heartwood | standees | 0.36 | 3 | 0.45 | 综合分 0.36 < 0.45（flat cartoon/vector illustration） | A flat, bold-outlined cartoon illustration with simplified wood-grain linework and minimal shading. |
| standee_coin_caravan | standees | 0.36 | 1 | 0.76 | 有文字/伪文字（gold glyph-like scroll motifs on the camel's body and neck）；综合分 0.36 < 0.45（paper-cut silhouette） | A flat black silhouette illustration with gold ornamental linework and minimal shading. |
| standee_gear_link | standees | 0.36 | 3 | 0.46 | 综合分 0.36 < 0.45（textured stencil print） | A flat, monochrome gear illustration with rough speckled print texture, bold silhouettes, and minimal tonal modelling. |
| standee_star_meteor | standees | 0.36 | 3 | 0.46 | 综合分 0.36 < 0.45（airbrushed digital illustration、写实/3D） | A softly shaded, stippled digital illustration with airbrushed glow and a three-dimensional orb, lacking the reference's engraved linework and hatching. |
| standee_coin_vault | standees | 0.36 | 3 | 0.46 | 综合分 0.36 < 0.45（3D-rendered metallic relief、写实/3D） | A polished 3D-rendered gold-and-black embossed medallion with smooth beveled relief and ornamental filigree. |
| standee_gear_diff | standees | 0.37 | 3 | 0.47 | 综合分 0.37 < 0.45（ink-splatter digital collage） | The candidate uses flat gear silhouettes, distressed textures, blue-grey washes and ink splatters in an abstract graphic collage style. |
| standee_node | standees | 0.37 | 2 | 0.63 | 综合分 0.37 < 0.45（flat paper-cut illustration） | A flat, grainy paper-cut botanical illustration with simplified shapes, muted colors, and almost no dimensional shading. |
| standee_shoot | standees | 0.37 | 2 | 0.63 | 综合分 0.37 < 0.45（flat vector/screen-print） | A flat, screen-print-like botanical illustration with simplified geometric forms, limited colors, crisp edges, and subtle grain. |
| bridge_sealcoin | cards | 0.38 | 3 | 0.49 | 有文字/伪文字（tiny repeated glyph-like marks on the chest's front panels）；东方风格；综合分 0.38 < 0.45（gold-foil print） | An ornate black-and-gold foil-print illustration with dense decorative linework, metallic texture, and stylized dimensional shading. |
| standee_tri | standees | 0.38 | 3 | 0.50 | 综合分 0.38 < 0.45（flat vector-style illustration） | A simplified flat botanical illustration with bold dark contours, muted solid-color leaves, and light grain texture. |
| standee_vine | standees | 0.38 | 3 | 0.51 | 东方风格；综合分 0.38 < 0.45（flat gold-leaf botanical motif） | A flat decorative botanical motif with sinuous tendrils, simplified leaves, and mottled gold fills. |
| standee_coin_partner | standees | 0.39 | 3 | 0.52 | 有文字/伪文字（embossed glyph-like markings on the gold coin）；东方风格；综合分 0.39 < 0.45（flat digital cartoon） | A flat digital cartoon with bold black outlines, simple color fills, ornate gold-patterned sleeves, and a lightly embossed coin. |
| standee_palm | standees | 0.39 | 3 | 0.53 | 综合分 0.39 < 0.45（flat gouache botanical illustration） | A flat, lightly textured botanical illustration with simple outlined leaves, sparse vein linework, and minimal shading. |
| coin_copper | cards | 0.39 | 3 | 0.53 | 有文字/伪文字（Embossed pseudo-text on the upright top coin and the coin lying at lower left）；东方风格；综合分 0.39 < 0.45（photorealistic gold-leaf collage、写实/3D） | A metallic gold-leaf collage combines realistically rendered embossed coins with flat East Asian cloud and wave motifs. |
| coin_horn | cards | 0.39 | 3 | 0.53 | 综合分 0.39 < 0.45（3D-rendered digital illustration、写实/3D） | A relief-like 3D digital illustration with realistic textures, metallic embossing, and ornate black-and-gold decoration. |
| standee_forge_furnace | standees | 0.39 | 4 | 0.38 | 综合分 0.39 < 0.45（3D render、写实/3D） | A dark, realistic 3D-rendered or thick-painted depiction with heavy chiaroscuro, textured surfaces, and glowing orange interior light. |
| standee_seal_ward | standees | 0.40 | 4 | 0.40 | 有文字/伪文字（tiny black glyph-like mark in the bottom orange enamel segment）；综合分 0.40 < 0.45（stained-glass-style enamel jewelry、写实/3D） | A glossy, photoreal product-style rendering of a cloisonné or stained-glass-like pendant with raised dark metal outlines. |
| standee_gold | standees | 0.40 | 3 | 0.56 | 综合分 0.40 < 0.45（textured flat vector illustration） | A flat, graphic botanical illustration with bold silhouettes, limited shading, and speckled print-like texture. |
| standee_coin_pawn | standees | 0.41 | 3 | 0.57 | 综合分 0.41 < 0.45（photorealistic 3D render、写实/3D） | A glossy photorealistic rendering of an ornate brass ornament with smooth metallic highlights and minimal illustrated linework. |
| bridge_goldgear | cards | 0.41 | 4 | 0.44 | 有文字/伪文字（repeated glyph-like motifs around the inner dark ring）；东方风格；综合分 0.41 < 0.45（gold-foil relief print） | A dense ornamental gold-foil print with embossed-looking concentric geometry, crisp linework, and stylized East Asian wave or cloud motifs. |
| star_meteor | cards | 0.41 | 6 | 0.14 | 综合分 0.41 < 0.45 | A vintage celestial print with ornate gold-foil linework, speckled texture, and softly glowing digital-painted light effects. |
| bridge_bell | cards | 0.43 | 2 | 0.77 | 有文字/伪文字（Top margin, left and right edges, and tiny pseudo-text glyphs along the construction lines）；综合分 0.43 < 0.45（antique engraving） | An antique engraved technical plate with fine crosshatching, metallic tinting, and geometric construction lines on aged paper. |
| coin_ledger | cards | 0.43 | 4 | 0.48 | 有文字/伪文字（tiny pseudo-text glyphs along the inner margins of the open book）；综合分 0.43 < 0.45（ornate antique engraving） | An ornate antique-engraving style with fine hatching, gilded filigree, stippled textures, and densely decorative framing. |
| standee_gear_core | standees | 0.44 | 2 | 0.80 | 综合分 0.44 < 0.45（photograph、写实/3D） | A photorealistic cutout photograph of an antique brass skeleton pocket watch with exposed gears and jewel bearings. |
| standee_coin_copper | standees | 0.44 | 3 | 0.65 | 有文字/伪文字（large embossed glyph in the center of the gold coin）；综合分 0.44 < 0.45（3D-rendered metallic illustration、写实/3D） | The candidate is a glossy, realistically shaded 3D-style rendering of an embossed gold coin and coin stack. |
| gear_diff | cards | 0.47 | 3 | 0.72 | 有文字/伪文字（tiny pseudo-text at the bottom center and on several machine plates） | An antique hand-colored technical engraving with dense linework, hatching, metallic shading, and aged paper texture. |
| gear_shaft | cards | 0.48 | 3 | 0.74 | 有文字/伪文字（cropped along the bottom edge beneath the object） | A detailed antique technical-plate rendering with engraved textures and realistic metallic modeling. |
| gear_hub | cards | 0.48 | 4 | 0.59 | 有文字/伪文字（tiny cropped pseudo-text at the bottom-left edge） | A heavily shaded faux-3D digital illustration with crisp outlines, dimensional metallic surfaces, distressed print texture, and ornate antique framing. |
| standee_gear_perpetual | standees | 0.48 | 4 | 0.60 | 有文字/伪文字（tiny glyph-like markings on the central gold hub） | A flat hand-coloured engraving with fine ink outlines, stippled shading, and aged print texture. |
| standee_coin_horn | standees | 0.49 | 5 | 0.47 | 有文字/伪文字（pseudo-letter motifs on the horn's rim and patterned bands） | The candidate is a glossy, realistically shaded digital illustration with bold contours, saturated colors, and ornate pseudo-text decoration. |
| coin_bank | cards | 0.52 | 7 | 0.24 | 有文字/伪文字（glyph-like ornament along the frieze beneath the pediment） | A flat, highly ornamental architectural print with crisp outlines, stippled texture, and distressed gold-foil-like detailing. |
| coin_bond | cards | 0.52 | 4 | 0.70 | 有文字/伪文字（embossed gold plaque at the top center） | An ornate baroque engraving-style illustration with fine ink contours, hatched shading, and faux-gilded filigree. |
| standee_bridge_goldgear | standees | 0.54 | 5 | 0.59 | 有文字/伪文字（gold glyph-like motifs around the dark outer ring）；东方风格 | A photo-like 3D-rendered ornamental metal artifact with gold-foil textures, dark enamel, and crisp cut-out edges. |
| gear_cog | cards | 0.56 | 5 | 0.64 | 有文字/伪文字（cropped cursive annotations along the top edge, vertical inscription at lower right, and glyph-like ornament on the pedestal plaque） | The candidate is a hand-colored antique technical engraving with dense crosshatching, dimensional shading, and aged-paper texture. |
| standee_gear_hub | standees | 0.57 | 4 | 0.83 | 有文字/伪文字（tiny embossed glyph-like markings on the upper and lower central vertical struts） | An ornate brass mechanism rendered as a realistic 3D metallic cutout with specular shading and embossed detail. |
| star_chart | cards | 0.57 | 8 | 0.23 | 有文字/伪文字（diagonal band on the armillary sphere） | A distressed antique-print illustration with gold linework, engraved hatching, flat color fields, and grainy lithographic texture. |
| coin_contract | cards | 0.62 | 6 | 0.65 | 东方风格 | A polished digital ornamental illustration with flat patterned forms, fine gold linework, faux-paper texture, and softly shaded ribbon, scroll, and feather. |
| standee_star_astrolabe | standees | 0.70 | 7 | 0.69 | 有文字/伪文字（pseudo-text glyphs around the outer blue ring and upper inner arc） | A polished 3D-rendered brass-and-enamel emblem with beveled edges, smooth specular shading, and crisp ornamental detail. |
| standee_coin_bond | standees | 0.71 | 7 | 0.72 | 有文字/伪文字（tiny embossed glyph-like marks on the two coins atop the ribbon） | A hand-inked antique illustration with fine outlines, restrained hatching, muted color washes, and lightly textured surfaces. |
| gear_escape | cards | 0.77 | 8 | 0.73 | 有文字/伪文字（around the upper circular dial） | A weathered antique-print illustration with crisp ink outlines, flat blue-and-gold fills, and stippled engraving-like shading. |
| curl | cards | 0.80 | 8 | 0.79 | 有文字/伪文字（tiny red pseudo-glyphs at the lower right, just above the flower cluster） | A flat, textured Art Deco botanical print with fine ink-like linework, muted colors, and a distressed antique-paper finish. |
| flower | cards | 0.80 | 8 | 0.80 | 东方风格 | A flat, distressed print-like botanical illustration with crisp geometric ornament, fine vein lines, and a restrained red, gold, cream, and dark green palette. |

## 全部明细

| 图 | 种类 | 结论 | 综合分 | 画风分 | 直方图 | 备注 |
|---|---|---|---|---|---|---|
| berry | cards | 合格 | 1.00 | 10 | 1.00 |  |
| bridge_bell | cards | 不合格 | 0.43 | 2 | 0.77 | antique engraving |
| bridge_goldgear | cards | 不合格 | 0.41 | 4 | 0.44 | gold-foil relief print |
| bridge_lockvine | cards | 合格 | 0.49 | 4 | 0.62 | engraving |
| bridge_mint | cards | 不合格 | 0.17 | 2 | 0.14 | 配色偏离；dark fantasy digital painting |
| bridge_mirrorforge | cards | 不合格 | 0.27 | 2 | 0.37 | photorealistic 3D-rendered collage |
| bridge_sealcoin | cards | 不合格 | 0.38 | 3 | 0.49 | gold-foil print |
| bridge_spiritfruit | cards | 合格 | 0.51 | 7 | 0.23 | 配色偏离 |
| bridge_starfire | cards | 不合格 | 0.14 | 1 | 0.20 | 配色偏离；realistic digital painting |
| bud | cards | 合格 | 0.80 | 8 | 0.79 |  |
| burl | cards | 合格 | 0.87 | 9 | 0.82 |  |
| coin_bank | cards | 不合格 | 0.52 | 7 | 0.24 | 配色偏离 |
| coin_bond | cards | 不合格 | 0.52 | 4 | 0.70 | gilded engraving |
| coin_caravan | cards | 合格 | 0.67 | 8 | 0.47 |  |
| coin_contract | cards | 不合格 | 0.62 | 6 | 0.65 | digital vector illustration |
| coin_copper | cards | 不合格 | 0.39 | 3 | 0.53 | photorealistic gold-leaf collage |
| coin_horn | cards | 不合格 | 0.39 | 3 | 0.53 | 3D-rendered digital illustration |
| coin_ledger | cards | 不合格 | 0.43 | 4 | 0.48 | ornate antique engraving |
| coin_partner | cards | 不合格 | 0.36 | 3 | 0.44 | 3D-rendered ornamental illustration |
| coin_pawn | cards | 不合格 | 0.35 | 3 | 0.42 | ornate metallic digital illustration |
| coin_vault | cards | 不合格 | 0.30 | 2 | 0.44 | 3D-rendered metallic relief |
| curl | cards | 不合格 | 0.80 | 8 | 0.79 |  |
| curse_debt | cards | 不合格 | 0.29 | 2 | 0.43 | photorealistic still-life collage |
| dead | cards | 合格 | 0.66 | 6 | 0.76 | paper-cut collage |
| flower | cards | 不合格 | 0.80 | 8 | 0.80 |  |
| forge_altar | cards | 不合格 | 0.13 | 1 | 0.18 | 配色偏离；realistic fantasy digital painting |
| forge_anvil | cards | 不合格 | 0.12 | 1 | 0.14 | 配色偏离；photorealistic digital painting |
| forge_ash | cards | 不合格 | 0.13 | 1 | 0.18 | 配色偏离；photorealistic digital painting |
| forge_bellows | cards | 不合格 | 0.12 | 1 | 0.15 | 配色偏离；photorealistic 3D render |
| forge_coal | cards | 不合格 | 0.09 | 1 | 0.07 | 配色偏离；photorealistic digital render |
| forge_ember | cards | 不合格 | 0.14 | 1 | 0.20 | 配色偏离；photorealistic digital painting |
| forge_furnace | cards | 不合格 | 0.11 | 1 | 0.12 | 配色偏离；dark fantasy digital painting |
| forge_kindle | cards | 不合格 | 0.12 | 1 | 0.14 | 配色偏离；photography |
| forge_phoenix | cards | 不合格 | 0.18 | 2 | 0.16 | 配色偏离；realistic digital painting |
| fork | cards | 合格 | 0.82 | 8 | 0.86 |  |
| fruit | cards | 合格 | 0.78 | 8 | 0.76 |  |
| gear_cog | cards | 不合格 | 0.56 | 5 | 0.64 | hand-colored engraving |
| gear_core | cards | 合格 | 0.57 | 5 | 0.67 | engraved line illustration |
| gear_diff | cards | 不合格 | 0.47 | 3 | 0.72 | engraving |
| gear_escape | cards | 不合格 | 0.77 | 8 | 0.73 |  |
| gear_hub | cards | 不合格 | 0.48 | 4 | 0.59 | 3D-rendered digital illustration |
| gear_link | cards | 合格 | 0.77 | 8 | 0.73 |  |
| gear_perpetual | cards | 合格 | 0.46 | 3 | 0.71 | antique technical engraving |
| gear_rivet | cards | 合格 | 0.49 | 4 | 0.63 |  |
| gear_shaft | cards | 不合格 | 0.48 | 3 | 0.74 | realistic 3D-rendered technical illustration |
| gear_spring | cards | 合格 | 0.52 | 4 | 0.70 | hand-colored engraving |
| gold | cards | 合格 | 0.79 | 8 | 0.77 |  |
| heartwood | cards | 合格 | 0.82 | 9 | 0.71 |  |
| leaf | cards | 合格 | 0.76 | 8 | 0.70 |  |
| mirror_echo | cards | 不合格 | 0.21 | 2 | 0.22 | 配色偏离；digital painting |
| mirror_frame | cards | 不合格 | 0.33 | 3 | 0.38 | 3D-rendered digital illustration |
| mirror_glass | cards | 不合格 | 0.20 | 2 | 0.21 | 配色偏离；photographic 3D render |
| mirror_kaleido | cards | 不合格 | 0.22 | 2 | 0.25 | 配色偏离；3D render |
| mirror_myriad | cards | 不合格 | 0.32 | 5 | 0.04 | 配色偏离；watercolor landscape |
| mirror_phantom | cards | 不合格 | 0.09 | 1 | 0.07 | 配色偏离；photorealistic digital art |
| mirror_prism | cards | 不合格 | 0.30 | 3 | 0.31 | 3D-rendered digital illustration |
| mirror_silver | cards | 不合格 | 0.30 | 3 | 0.31 | vintage engraving collage |
| mirror_twin | cards | 不合格 | 0.23 | 1 | 0.41 | 3D render |
| moss | cards | 合格 | 0.83 | 8 | 0.87 |  |
| nectar | cards | 合格 | 0.72 | 7 | 0.74 |  |
| node | cards | 合格 | 0.83 | 9 | 0.71 |  |
| oak | cards | 合格 | 0.66 | 7 | 0.60 |  |
| palm | cards | 合格 | 0.76 | 8 | 0.71 |  |
| pod | cards | 合格 | 0.85 | 8 | 0.92 |  |
| rot | cards | 合格 | 0.75 | 7 | 0.83 |  |
| seal_box | cards | 不合格 | 0.19 | 2 | 0.18 | 配色偏离；stained glass |
| seal_break | cards | 不合格 | 0.20 | 1 | 0.34 | stained glass |
| seal_chain | cards | 不合格 | 0.18 | 1 | 0.29 | stained glass |
| seal_hoard | cards | 不合格 | 0.21 | 2 | 0.22 | 配色偏离；stained glass |
| seal_rune | cards | 不合格 | 0.18 | 2 | 0.15 | 配色偏离；3D-rendered stained glass |
| seal_thunder | cards | 不合格 | 0.18 | 2 | 0.15 | 配色偏离；stained glass |
| seal_ward | cards | 不合格 | 0.22 | 2 | 0.24 | 配色偏离；stained glass |
| seal_wax | cards | 不合格 | 0.27 | 2 | 0.38 | stained glass |
| shoot | cards | 合格 | 0.84 | 8 | 0.90 |  |
| side | cards | 合格 | 0.78 | 8 | 0.74 |  |
| star_astrolabe | cards | 合格 | 0.46 | 7 | 0.10 | 配色偏离 |
| star_chart | cards | 不合格 | 0.57 | 8 | 0.23 | 配色偏离 |
| star_comet | cards | 不合格 | 0.11 | 1 | 0.11 | 配色偏离；digital particle render |
| star_dial | cards | 不合格 | 0.24 | 3 | 0.16 | 配色偏离；engraving |
| star_meteor | cards | 不合格 | 0.41 | 6 | 0.14 | 配色偏离 |
| star_moon | cards | 合格 | 0.57 | 7 | 0.39 |  |
| star_retro | cards | 合格 | 0.46 | 7 | 0.10 | 配色偏离 |
| star_sand | cards | 合格 | 0.52 | 7 | 0.25 | 配色偏离 |
| star_tide | cards | 合格 | 0.54 | 8 | 0.14 | 配色偏离 |
| stem | cards | 合格 | 0.84 | 8 | 0.90 |  |
| tri | cards | 合格 | 0.84 | 9 | 0.75 |  |
| twinvine | cards | 合格 | 0.81 | 8 | 0.84 |  |
| vine | cards | 合格 | 0.83 | 8 | 0.87 |  |
| standee_berry | standees | 不合格 | 0.20 | 2 | 0.21 | 配色偏离；stencil print |
| standee_bridge_bell | standees | 合格 | 0.46 | 2 | 0.84 | photorealistic 3D render |
| standee_bridge_goldgear | standees | 不合格 | 0.54 | 5 | 0.59 | photographic artifact cutout |
| standee_bridge_lockvine | standees | 合格 | 0.83 | 8 | 0.87 |  |
| standee_bridge_mint | standees | 不合格 | 0.25 | 3 | 0.17 | 配色偏离；digital fantasy painting |
| standee_bridge_mirrorforge | standees | 不合格 | 0.25 | 2 | 0.32 | surreal digital rendering |
| standee_bridge_sealcoin | standees | 不合格 | 0.34 | 4 | 0.24 | 配色偏离；bold inked digital illustration |
| standee_bridge_spiritfruit | standees | 不合格 | 0.29 | 2 | 0.42 | 3D-rendered paper-cut illustration |
| standee_bridge_starfire | standees | 不合格 | 0.23 | 2 | 0.28 | watercolor cartoon illustration |
| standee_bud | standees | 不合格 | 0.29 | 2 | 0.42 | flat vector/cut-paper illustration |
| standee_burl | standees | 不合格 | 0.26 | 2 | 0.35 | flat cut-paper/screenprint illustration |
| standee_coin_bank | standees | 合格 | 0.48 | 3 | 0.74 | flat vector illustration |
| standee_coin_bond | standees | 不合格 | 0.71 | 7 | 0.72 |  |
| standee_coin_caravan | standees | 不合格 | 0.36 | 1 | 0.76 | paper-cut silhouette |
| standee_coin_contract | standees | 不合格 | 0.35 | 3 | 0.43 | 3D render |
| standee_coin_copper | standees | 不合格 | 0.44 | 3 | 0.65 | 3D-rendered metallic illustration |
| standee_coin_horn | standees | 不合格 | 0.49 | 5 | 0.47 | glossy 3D digital illustration |
| standee_coin_ledger | standees | 不合格 | 0.34 | 1 | 0.69 | 3D render |
| standee_coin_partner | standees | 不合格 | 0.39 | 3 | 0.52 | flat digital cartoon |
| standee_coin_pawn | standees | 不合格 | 0.41 | 3 | 0.57 | photorealistic 3D render |
| standee_coin_vault | standees | 不合格 | 0.36 | 3 | 0.46 | 3D-rendered metallic relief |
| standee_curl | standees | 不合格 | 0.24 | 2 | 0.31 | watercolor |
| standee_curse_debt | standees | 合格 | 0.67 | 7 | 0.63 |  |
| standee_dead | standees | 不合格 | 0.27 | 2 | 0.37 | flat botanical vector illustration |
| standee_flower | standees | 不合格 | 0.30 | 2 | 0.46 | flat vector-like illustration |
| standee_forge_altar | standees | 不合格 | 0.34 | 3 | 0.40 | digital painting |
| standee_forge_anvil | standees | 不合格 | 0.20 | 2 | 0.21 | 配色偏离；photograph |
| standee_forge_ash | standees | 不合格 | 0.22 | 2 | 0.26 | grainy silhouette |
| standee_forge_bellows | standees | 不合格 | 0.26 | 3 | 0.20 | 配色偏离；flat screen-print illustration |
| standee_forge_coal | standees | 不合格 | 0.20 | 2 | 0.19 | 配色偏离；3D-rendered digital illustration |
| standee_forge_ember | standees | 不合格 | 0.21 | 1 | 0.38 | photographic cutout |
| standee_forge_furnace | standees | 不合格 | 0.39 | 4 | 0.38 | 3D render |
| standee_forge_kindle | standees | 不合格 | 0.21 | 2 | 0.23 | 配色偏离；watercolor |
| standee_forge_phoenix | standees | 不合格 | 0.27 | 3 | 0.23 | 配色偏离；digital painting |
| standee_fork | standees | 不合格 | 0.28 | 2 | 0.40 | distressed flat vector graphic |
| standee_fruit | standees | 不合格 | 0.22 | 2 | 0.25 | flat gouache/screen-print illustration |
| standee_gear_cog | standees | 合格 | 1.00 | 10 | 1.00 |  |
| standee_gear_core | standees | 不合格 | 0.44 | 2 | 0.80 | photograph |
| standee_gear_diff | standees | 不合格 | 0.37 | 3 | 0.47 | ink-splatter digital collage |
| standee_gear_escape | standees | 合格 | 0.78 | 8 | 0.76 |  |
| standee_gear_hub | standees | 不合格 | 0.57 | 4 | 0.83 | 3D render |
| standee_gear_link | standees | 不合格 | 0.36 | 3 | 0.46 | textured stencil print |
| standee_gear_perpetual | standees | 不合格 | 0.48 | 4 | 0.60 | hand-coloured engraving |
| standee_gear_rivet | standees | 不合格 | 0.19 | 3 | 0.02 | 配色偏离；watercolor-style digital painting |
| standee_gear_shaft | standees | 不合格 | 0.35 | 3 | 0.42 | photorealistic 3D render |
| standee_gear_spring | standees | 合格 | 0.58 | 6 | 0.56 |  |
| standee_gold | standees | 不合格 | 0.40 | 3 | 0.56 | textured flat vector illustration |
| standee_heartwood | standees | 不合格 | 0.36 | 3 | 0.45 | flat cartoon/vector illustration |
| standee_leaf | standees | 不合格 | 0.24 | 2 | 0.31 | flat vector illustration |
| standee_mirror_echo | standees | 不合格 | 0.18 | 1 | 0.31 | flat vector illustration |
| standee_mirror_frame | standees | 合格 | 0.52 | 7 | 0.25 |  |
| standee_mirror_glass | standees | 不合格 | 0.21 | 2 | 0.22 | 配色偏离；photographic composite |
| standee_mirror_kaleido | standees | 不合格 | 0.17 | 2 | 0.12 | 配色偏离；flat decorative ornament |
| standee_mirror_myriad | standees | 不合格 | 0.27 | 3 | 0.23 | 配色偏离；3D-rendered paper sculpture |
| standee_mirror_phantom | standees | 不合格 | 0.16 | 1 | 0.24 | 配色偏离；flat digital gouache illustration |
| standee_mirror_prism | standees | 不合格 | 0.26 | 1 | 0.50 | photorealistic 3D render |
| standee_mirror_silver | standees | 不合格 | 0.14 | 1 | 0.19 | 配色偏离；photorealistic 3D render |
| standee_mirror_twin | standees | 不合格 | 0.15 | 1 | 0.21 | 配色偏离；photographic sculpture |
| standee_moss | standees | 不合格 | 0.34 | 2 | 0.55 | flat gouache collage |
| standee_nectar | standees | 不合格 | 0.31 | 3 | 0.32 | flat vector illustration |
| standee_node | standees | 不合格 | 0.37 | 2 | 0.63 | flat paper-cut illustration |
| standee_oak | standees | 不合格 | 0.25 | 2 | 0.33 | flat vector illustration |
| standee_palm | standees | 不合格 | 0.39 | 3 | 0.53 | flat gouache botanical illustration |
| standee_pod | standees | 不合格 | 0.33 | 3 | 0.38 | flat cut-paper illustration |
| standee_rot | standees | 不合格 | 0.29 | 2 | 0.42 | flat cut-paper illustration |
| standee_seal_box | standees | 合格 | 0.53 | 8 | 0.12 | 配色偏离 |
| standee_seal_break | standees | 不合格 | 0.30 | 2 | 0.45 | stained glass |
| standee_seal_chain | standees | 不合格 | 0.20 | 1 | 0.35 | stained glass |
| standee_seal_hoard | standees | 不合格 | 0.23 | 2 | 0.27 | stained-glass fantasy cartoon |
| standee_seal_rune | standees | 不合格 | 0.21 | 1 | 0.37 | stained glass |
| standee_seal_thunder | standees | 不合格 | 0.25 | 3 | 0.18 | 配色偏离；stained glass |
| standee_seal_ward | standees | 不合格 | 0.40 | 4 | 0.40 | stained-glass-style enamel jewelry |
| standee_seal_wax | standees | 不合格 | 0.29 | 2 | 0.43 | enamel pin |
| standee_shoot | standees | 不合格 | 0.37 | 2 | 0.63 | flat vector/screen-print |
| standee_side | standees | 不合格 | 0.27 | 2 | 0.37 | flat vector botanical illustration |
| standee_star_astrolabe | standees | 不合格 | 0.70 | 7 | 0.69 |  |
| standee_star_chart | standees | 不合格 | 0.31 | 1 | 0.62 | photorealistic 3D product render |
| standee_star_comet | standees | 不合格 | 0.23 | 2 | 0.27 | watercolor illustration |
| standee_star_dial | standees | 合格 | 0.47 | 5 | 0.43 | ink-and-watercolor illustration |
| standee_star_meteor | standees | 不合格 | 0.36 | 3 | 0.46 | airbrushed digital illustration |
| standee_star_moon | standees | 不合格 | 0.28 | 2 | 0.41 | photographic collage |
| standee_star_retro | standees | 不合格 | 0.33 | 4 | 0.23 | 配色偏离；minimalist gold-line digital illustration |
| standee_star_sand | standees | 不合格 | 0.30 | 3 | 0.31 | flat vector illustration |
| standee_star_tide | standees | 不合格 | 0.23 | 2 | 0.27 | engraved print illustration |
| standee_stem | standees | 不合格 | 0.26 | 2 | 0.36 | flat vector illustration |
| standee_tri | standees | 不合格 | 0.38 | 3 | 0.50 | flat vector-style illustration |
| standee_twinvine | standees | 不合格 | 0.33 | 2 | 0.53 | flat vector illustration |
| standee_vine | standees | 不合格 | 0.38 | 3 | 0.51 | flat gold-leaf botanical motif |
