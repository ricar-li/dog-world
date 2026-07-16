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
