# Nano Banana 3 八向与原生分层

用项目已认可的怪物正背参考。小僵尸的可复用源在 `art_source/enemies/cyber_pixels/zombie8`。先检查是否已有合格母版。新出图时使用已配置的 sofunny-image 工具，先核对模型和参数支持。示例为 PowerShell，`$cli` 指向实际安装的 `scripts/sofunny-image.js`，`$front` 和 `$back` 指向正背参考，`$work` 为工程外独立空目录。不要把密钥写入命令、文件或日志。

## 第一遍画整套

在 $turnPrompt 中替换角色特征、实际镜头值，保留方向顺序和安全边距。

> 按正背参考绘制同一只怪物的八向像素精灵，示例为薄荷绿大圆脑袋、黄眼、小门牙、红色破卫衣、深色短裤、赤脚的小僵尸。饱满卡通比例、清楚的深蓝像素描边和有限色阶。镜头从上往下约 38°，能看到头顶和肩顶。固定俯角和体积。透明 16∶9 画布严格四列两排，格内自然站姿，双脚略分，基线相同，留约 9% 安全边。第一排依次正面、右前、正右侧、右后，第二排背面、左后、正左侧、左前。每格只有一只，无地面、阴影、文字、边框和分隔线。

```powershell
node $cli --model gemini-nano-banana-3 --image-size 2K --aspect-ratio 16:9 --thinking-level high --background transparent --input $front --input $back --output "$work/turn.png" --prompt $turnPrompt
```

查看整图，确认方向无重复、体积稳定、没有烘焙底影或假透明。确认输出后再拆层。

## 第二遍调用原生分层

将下面模板按角色替换，赋给 $layersPrompt。把模型返回的每张图层都保留下来。

> 把这张八方向游戏精灵图原生拆成六张独立透明 PNG。每张保持完整原画布、4×2 格子、各方向坐标和像素边缘，补齐被遮挡处。第一张仅八颗完整的头连耳朵。第二张仅八个躯干带腰部，补齐领口，去掉袖子和四肢。第三张仅八条角色自身的右手臂含袖子与手，正面时在屏幕左侧。第四张仅八条左臂含袖子与手。第五张仅八只右脚含短裤腿。第六张仅八只左脚含短裤腿。每个方向都要完整，避免复制其他部件。不带地面、底色、阴影、文字和格线。

```powershell
node $cli --model gemini-nano-banana-3 --image-size 2K --aspect-ratio 16:9 --thinking-level high --layer-decomposition true --layer-max-images 6 --input "$work/turn.png" --output "$work/layers" --prompt $layersPrompt
```

检查六个独立文件的内容和透明度。小僵尸源画幅为 2720×1530，单格 680×765，模型分层 2、1、5、6、3、4 对应骨架 Core、Head、FootL、FootR、ArmL、ArmR。L/R 在这套骨架中按正面图的屏幕左右命名，转到背面关节 ID 不变。局部遮挡顺序看各方向 `ORDER`。不要镜像代替非对称分件。没有原生六层输出时不要用整图仿造。
