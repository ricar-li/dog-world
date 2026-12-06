# Dog World（狗狗世界）· Agent Handoff

## 一句话
SwiftUI + SpriteKit 养小狗沙盒：多品种、工具、生小狗、盖房子、日夜。中文 UI，iPhone+iPad+Mac。

## 构建

```bash
export DEVELOPER_DIR=/Users/ricarli/Downloads/Xcode-beta.app/Contents/Developer
cd /Users/ricarli/Desktop/Dog
xcodebuild -project DogWorld.xcodeproj -scheme "Dog World" \
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' \
  -derivedDataPath build build
```

- Scheme 名带空格：`"Dog World"`
- Family `1,2` · iOS 17+ / macOS 14+ · Team 在 pbxproj
- 存档：Application Support `DogWorld/save.json`
- 单元测试：`Tests/DogWorldTests`（逻辑；不测 SpriteKit）

## 关键文件

| 文件 | 职责 |
|------|------|
| `UI/HUDView.swift` | 工具条、地点、菜单、coach |
| `UI/GameContainerView.swift` | SpriteView + 点击桥 |
| `Game/GameScene.swift` | 世界、工具脚本、`isBusy` |
| `Game/ToolActions.swift` | 跑去砍/挖/盖 |
| `Models/GameState.swift` | 存档状态 |
| `Game/SoundFactory.swift` | SFX + `isMuted` |

## 已完成（2026-07-16）

- [x] 工具 3s disarm：**同时** `onTool(nil)`；切换工具取消旧 Task  
- [x] **`isBusy`**：工具动画中忽略移动打断  
- [x] HUD **safeArea** 顶底  
- [x] **菜单**收纳：换装/换狗/重来/静音  
- [x] 静音接 `SoundFactory.shared.isMuted`  
- [x] 首次 coach（`dogworld.hasSeenCoach`）  

## v2 花园更新（2026-12-06，在原版基础上增量改）

- 地图 4 屏 → **8 屏**；右半边场景是左半边的镜像（`sceneryMirror`），密度不变；可砍的树 7 → 13 棵
- **立体**：远山+云（视差 0.8）、近山（0.55）、前景草丛/贝壳/海草（-0.25，盖在狗前面）；树和狗窝加地面阴影
- **新工具（工具栏左边一组，带「新」角标）**：`GardenController.swift`
  - 种地：开菜地(最多5块)→种子→🌱→🌿→成熟作物(每阶段7s，点它浇水直接长一阶)→收菜 +2💎；不选工具直接点熟菜/发光土包也能收
  - 挖洞：随机挖出 土豆/金币/宝石/旧骨头，或蚯蚓/螃蟹/小虾跑掉；靠近土包就是把骨头挖回来
  - 埋骨头：叼着骨头去挖坑埋好留 🐾 土包，25s 后发光=宝藏，挖出 +6💎
  - 摘花：草地/村庄/沙滩各 30 朵野花，叼在嘴里，每朵 +1💎，5 朵一束花 +5💎（`flowersPicked` 存档，老存档兼容）
- 狗嘴叼东西：`DogNode.carryInMouth` / `digPaws`；名字牌朝左时不再镜像
- 音效：新增 dig/chomp/grow/harvest/treasure/water/click；HUD 右上 🔊 开关，`dogworld.muted` 记住
- UX：选工具时底部出一句提示（5s 后自动取消，原来 3s）；飘字在名字上方并自动叠开；顶部横幅下移不挡按钮；老玩家首次进入弹一次「新玩法」
- bundle id 改为 `com.ricar.DogWorld`（小写那个已无法用免费账号注册）；iPad 旧存档备份在 docs/ipad-save-backup/

## 续作

1. 房子/种树 **跨地点持久化**  
2. 宝石可消费（小商店）  
3. `totalPlaySeconds` 要么做奖励要么删  
4. 换狗确认文案（小狗是否保留）  
5. 午睡点一下醒来（若未完成）  
6. 小屏 ambient 狗数量上限  
7. 提交 shared xcscheme（若缺失导致 CI 失败）  

## 回归

- 选斧头 3 秒后 UI 与场景都清空工具  
- 砍树中途点地：不中断成半截动画  
- 菜单静音后无声  
- 新用户看到 4 步 coach  

---

## 同系列其它游戏（路径）

| 游戏 | 路径 | Handoff |
|------|------|---------|
| 方块冒险 CubeQuest | `/Users/ricarli/Desktop/CubeQuest` | `HANDOFF.md` |
| 太阳系 SolarSystem | `/Users/ricarli/Desktop/SolarSystem` | `HANDOFF.md` |
| 坦克 Tank | `/Users/ricarli/Desktop/Tank` | `HANDOFF.md` |
| 象棋 ChessiPad | `/Users/ricarli/Desktop/ChessiPad` | `HANDOFF.md` |
| Minecraft-cc | `/Users/ricarli/Desktop/Minecraft-cc` | `HANDOFF.md` |
| 狗狗世界 Dog | `/Users/ricarli/Desktop/Dog` | `HANDOFF.md` |

> 总索引已取消；每局只读自己目录下的 `HANDOFF.md`。
