# M2-D 与 M3 首批验证记录

2026-12-19，Windows，Godot 4.7.2 Compatibility。使用本机 GODOT_BIN 指向的引擎，报告和截图保存在本地 artifacts/m2d-m3。操作路径见 [README](../README.md)。

## 自动化

- 运行 python tools/dev.py --output artifacts/m2d-m3 check。首关、双接触、损管、航行和出击均纳入回归。m2_support 对比提前返航与继续飞行的油耗和舰体。
- m2_endurance 对种子 0、270928、2147483647 各重开三次。每局确认 B2，母舰停车，以 ×50 推进一小时，每 30 模拟秒复测。检查时钟、重试重置、护航位置有限、敌舰在水面和母舰存活。累计九小时为模拟时间。此测试不测量真实帧率、内存增长或复杂绕岛能力。
- m3_air 覆盖加速接近、提前返航、僚机命令与档案、暂停、损伤、再次被击中、甲板窗口、取消返航、母舰沉没后改降及重试。图形复验可追加 --graphics --case m3_air --case m0_m1_hardening。
- 发现配置页新增选项导致开始出击按钮超出首屏。调整控制顺序后原可见性断言通过。

## 画面与人工复验

使用 python tools/dev.py capture dual-old --resolution 1920x1080。将模式替换为 grounding 或 intercept，分辨率另测 1280x720，每组另加 --weak-crt 生成弱 CRT。12 组均生成截图，人工抽查重叠旧回波、火灾、搁浅与拦截。720p 的侦察操作初版需滚动，压缩说明后复查可见。其余控件允许滚动。

尚需真人对照两种侦察路线，确认能否区分 A1 与 B2、解释旧观测与告警、判断何时保留僚机，以及能否根据燃油和甲板倒计时主动改降。历史生成页异常仍缺复现步骤。未进行发布包验收。

## M3 编队演练复验

2026-12-19。启动方法见 [编队回收](../README.md)。定向运行 python tools/dev.py check --case m3_formation --case m3_air，截图使用 python tools/dev.py capture formation --resolution 1280x720，另测 1920x1080 --weak-crt。本地报告目录为 artifacts/formation。

- 固定种子下分别验证派 W2 前出后提前返航、留队掩护引开 E1、忽略两次攻击失事。检查暂停冻结、威胁顺序、侦察不能即时记分、座机优先与解除指令进入档案。
- 甲板边界覆盖第 115 秒僚机到达，20 秒占用与下一轮整备重叠，座机应等到第 150 秒。母舰高速时僚机待降，沉没改降不能错误清除敌机。
- 仍需玩家确认双目标倒计时、派遣时机、回收顺序及燃油取舍是否清晰。未评估连续多架次或更大编队。

## M3 连续出击

2026-12-19。运行 python tools/dev.py check --case m3_sorties。使用 python tools/dev.py capture relaunch --resolution 1280x720 复查二次配置。报告与截图保存在本地 artifacts/sorties。

- 首次升空后召回 W2。核对暂停拒绝、召回记录、落地后油量冻结、甲板占用期间不能起飞。第二次移交推进两秒再取消，甲板仅应推进两秒，玩家仍可结算。再次升空后检查燃油、弹药、回收标志和第二次着舰结算。
- 检查低油返航解除优先、机场可达时改降、耗尽失事和损失保留。掩护损伤后母舰 10 kn 时待降，停车后回收，之后 W2 停飞。
- 此处采用原型平衡值。尚未测试真实玩家是否能读懂召回的代价，或是否值得为了僚机调整母舰航速。

## M3 甲板整备

2026-12-19，Windows，Godot 4.7.2。开启双接触与空中演练，召回 W2 后回舰，进入再次出击。库存和模拟工时见 [README](../README.md)。

- `python tools/dev.py test --graphics --case m3_sorties --case m3_formation --case m1_ui` 覆盖界面下令、回收占用、互斥、暂停、离开配置、跨窗口挂弹、抢修后复飞和 F1 记录。追加改降用例后单独重跑 m3_sorties，确认改降飞机不享受舰上补给，耗尽的库存随新局恢复。
- `python tools/dev.py capture relaunch` 核对 1280×720 和 1920×1080 默认 CRT、1600×900 弱 CRT。原演练开关位置改放三项整备，库存、工时和下方出击操作均可见。报告保存在本地 artifacts/deck。
- 尚需真人验证库存消耗和等待时间是否影响起飞选择，本轮未测性能。

## M3 跨架次拦截

2026-12-27，Windows，Godot 4.7.2。模拟秒数为首轮调参值，规则见 [README](../README.md)。

- m3_formation 使用固定位置安排首次接敌和脱离，之后沿用实际回舰、甲板等待和移交流程。验证暂停冻结、重整计时不重复、留在区域触发第二波、恢复 ×1 和 F1 记录。另测引开 E1 后 E2 单独返场、交战时降落、A1 失能阻止新一波和双机重新就绪。
- 图形模式复验 m3_formation、m3_air、m3_sorties、m1_ui。使用 python tools/dev.py capture relaunch 核对 720p、1080p 默认 CRT 和 900p 弱 CRT。第二架次标题新增返场估计，甲板等待单独列出。证据位于本地 artifacts/patrol。
- 未验证真人全程飞行时 120 秒和 480 秒对选择的影响，未测性能。待对照同一种子立即出击和先抢修的结果。
