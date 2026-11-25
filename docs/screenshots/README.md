# README 截图和动图

这里的十张图现在都是占位图，上面写着该放什么。截好以后用同名文件覆盖，两份 README（中文和英文）会一起更新，不用改链接。

| 文件 | 尺寸 | 放什么 | 走查截图里对应的一张 |
| --- | --- | --- | --- |
| `hero.png` | 1600 × 1000 | 今日一画，整幅画铺满展墙，右侧介绍栏展开 | `03b_info_expanded` |
| `intro.gif` | 1200 × 750 | 启动开场：画作满窗，题名落在空处，按空格进入 | 无，需要录屏 |
| `gallery.png` | 1600 × 1000 | 画廊，顶部打开一个筛选 | `06_gallery` |
| `viewer.gif` | 1200 × 750 | 在画廊点开一幅画，放大到赏画位置，再 ⌘= 放大细节 | 无，需要录屏（静帧见 `07_opened`、`08_zoomed`） |
| `history.png` | 1600 × 1000 | 足迹页或日历弹窗 | `06b_history_daily` 或 `09_calendar` |
| `settings.png` | 1600 × 1000 | 设置页，露出外观和作品包 | `10b_settings_card` |
| `theme-linen.png` | 1200 × 750 | 亚麻主题的今日一画 | `03_today` |
| `theme-night.png` | 1200 × 750 | 夜展主题的今日一画 | `13_today_night` |
| `theme-starry.png` | 1200 × 750 | 星月夜主题的今日一画 | `t_starry_today` |
| `theme-jiangshan.png` | 1200 × 750 | 青绿主题的今日一画 | `t_jiangshan_today` |

尺寸是建议值，保持 16:10 就行。README 里用 `width` 控制显示宽度，传 2 倍图也可以，只是仓库会大一些。

## 用走查脚本批量截图

```sh
cd day_art
./tool/tour.sh build/tour
```

脚本会启动一个测试用的 Giornata 窗口，逐页操作并截图到 `build/tour/`，结束后恢复原来的设置和数据。第一次运行要给终端开「屏幕录制」权限；跑的时候别碰键盘和鼠标。想让测试窗口开在屏幕右半边，可以加 `TOUR_FRAME="1280 610 1280 800"`（AppKit 坐标）。

## 录动图

用 ⇧⌘5 录一段屏幕（`.mov`），然后用 ffmpeg 转成 GIF：

```sh
ffmpeg -i intro.mov -vf "fps=15,scale=1200:-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse" intro.gif
```

GIF 最好控制在 10 MB 以内，太大的话 GitHub 页面加载会很慢。可以降到 `fps=12`，或者把宽度改成 960。

不想用 GIF 的话，也可以在 GitHub 网页上编辑 README，把 `.mp4` 直接拖进编辑框，GitHub 会生成一个 `user-attachments` 视频链接，用它替换对应的 `<img>` 那一行。

## 占位图怎么来的

占位图用浏览器渲染一个 HTML 模板生成，底色和朱砂色取自封面。全部换成真图以后，这一节可以删掉。
