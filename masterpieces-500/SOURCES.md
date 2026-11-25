# 图源与授权清单

生成日期 2026-11-20。逐幅的来源记录页、原图地址、校验值和授权写在 [manifest.json](manifest.json) 与 [manifest.csv](manifest.csv)。

## 汇总

| 图源 | 幅数 | 授权表述 | 说明 |
| --- | ---: | --- | --- |
| Wikimedia Commons | 386 | 公有领域（逐幅标注 PD 模板，见各文件页面） | 维基共享资源上标为公有领域（PD-Art / PD-old）的文件；取缩略图服务的 3840 px 宽版本（原图服务器对通用客户端限流，宽度不足 3840 px 的文件未收录）。 |
| The Metropolitan Museum of Art | 57 | CC0 1.0 (The Met Open Access) | 开放 API，`isPublicDomain` 为真才收；图片取 `primaryImage` 原图。 |
| National Gallery of Art, Washington | 34 | CC0 1.0 (National Gallery of Art Open Access) | 开放数据 `openaccess = 1`；IIIF 最大 4096 px。 |
| Art Institute of Chicago | 11 | CC0 1.0 (Art Institute of Chicago, public-domain work) | 公共领域作品，经 IIIF 取图；馆方允许名单最大 3000 px。 |
| Rijksmuseum | 10 | Public Domain Mark 1.0 (Rijksmuseum) | Linked Art 记录里图像带 Public Domain Mark；IIIF `max`。 |
| Cleveland Museum of Art | 2 | CC0 1.0 (Cleveland Museum of Art Open Access) | 开放 API，`share_license_status` 为 CC0；优先取 TIFF 原图并转 JPEG。 |

## 筛选口径

- 画家卒于 1955 年或更早（保护期 70 年已满），且作品创作年代不晚于 1929 年（美国公有领域门槛为 1930 年前出版，留一年余量）；
- 优先使用馆方明示 CC0 / 公有领域标识的图像（第一层）；馆方图像最长边小于 3000 px，或维基共享资源的文件明显更大时，改用后者（第二层）；
- 第二层只收授权简称为 Public domain / CC0 / PD-* 的文件，排除任何要求署名或相同方式共享的照片授权。

## 各馆条款

- The Met：[Open Access](https://www.metmuseum.org/about-the-met/policies-and-documents/open-access)（CC0）
- Art Institute of Chicago：[API 说明](https://api.artic.edu/docs/)；公共领域作品数据与图像为 CC0（`description` 字段为 CC BY 4.0，本包不使用）
- Cleveland Museum of Art：[Open Access](https://www.clevelandart.org/open-access)（CC0）
- National Gallery of Art：[Free Images and Open Access](https://www.nga.gov/artworks/free-images-and-open-access)（CC0）
- Rijksmuseum：[Public Domain Mark 1.0](https://creativecommons.org/publicdomain/mark/1.0/)，数据 [CC0](https://creativecommons.org/publicdomain/zero/1.0/)
- Wikimedia Commons：[Commons:Reuse of PD-Art photographs](https://commons.wikimedia.org/wiki/Commons:Reuse_of_PD-Art_photographs)
