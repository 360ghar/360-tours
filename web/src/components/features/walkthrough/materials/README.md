# Surface maps for the Three.js walkthrough

These assets use the [CC0 1.0 Universal public domain dedication](https://creativecommons.org/publicdomain/zero/1.0/). See the [Poly Haven licence](https://polyhaven.com/license) and [ambientCG licence](https://docs.ambientcg.com/license/). The viewer loads the local WebP files only. The finishes are illustrative and do not verify the materials of the property.

The source files are 1K JPEGs. The table gives each source's approximate tile width and the scale used by the viewer. The floor UVs span 2.4 m. All other UVs use metres. The textile patterns are enlarged so the weave stays visible at walking distance.

| Files | Source | Creator | Source width | Rendered width | WebP dimensions |
| --- | --- | --- | ---: | ---: | --- |
| boards, boards-n, boards-ao | [Laminate Floor 03](https://polyhaven.com/a/laminate_floor_03) | Charlotte Baglioni and Dario Barresi | 2.08 m | 2.40 m | 1024², 768², 512² |
| oak, oak-n, oak-r | [Oak Veneer 01](https://polyhaven.com/a/oak_veneer_01) | Jenelle van Heerden | 1.83 m | 1.47 m | 1024², 512², 512² |
| plaster, plaster-n | [Plastered Wall](https://polyhaven.com/a/plastered_wall) | Amal Kumar | 2.00 m | 2.00 m | 768², 512² |
| stone, stone-n | [Marble 01](https://polyhaven.com/a/marble_01) | Rob Tuytel | 1.50 m | 1.50 m | 768², 512² |
| boucle, boucle-n | [Curly Teddy Natural](https://polyhaven.com/a/curly_teddy_natural) | colormass and Rico Cilliers | 0.34 m | 0.43 m | 512 × 505 |
| linen, linen-n | [Hessian 380](https://polyhaven.com/a/hessian_380) | colormass and Rico Cilliers | 0.27 m | 0.60 m | 512² |
| knit, knit-n | [Poly Wool Herringbone](https://polyhaven.com/a/poly_wool_herringbone) | colormass and Rico Cilliers | 0.27 m | 0.88 m | 502 × 512 |
| slab | [Marble 021](https://ambientcg.com/a/Marble021) | ambientCG | Procedural | 1.49 m | 768² |

Poly Haven hosts each map at `https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/{id}/{id}_{map}_1k.jpg`. Use the ID at the end of the source link. The base colour uses `diff` in sRGB. The other maps use linear data. The suffixes `-n`, `-r` and `-ao` denote OpenGL normals (`nor_gl`), roughness (`rough`) and ambient occlusion (`ao`). The slab uses `Marble021_1K-JPG_Color.jpg` from the [ambientCG archive](https://ambientcg.com/get?file=Marble021_1K-JPG.zip).

The 17 source maps total 12,060,119 bytes. The WebP copies total 1,679,346 bytes. They retain the original aspect ratios. The material library sets colour, roughness, normal strength and repeat at runtime. The darker walnut finish shares the oak scan.

## Frosted glass

`green.webp` (128 × 144, 2,470 bytes) is a baked light transmission map for a frosted pane. The daylight comes from [Green Sanctuary](https://polyhaven.com/a/green_sanctuary) by Andreas Mischok. The [source HDR scan](https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/1k/green_sanctuary_1k.hdr) uses the same CC0 dedication.

For each texel, 168 rays sample a leafy patch of daylight with angular scatter of 0.025 radians. A film tint approximates the scattering in the glass. This map illustrates light transmission. It does not show the view from the property. With the glass map, the 18 WebP files total 1,681,816 bytes.
