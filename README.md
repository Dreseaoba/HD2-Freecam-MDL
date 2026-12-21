# Freecam 1.2.2

Free camera for inspecting armor and taking screenshots in HELLDIVERS 2. Requires MDL3. IAS is optional and used only for simulated wardrobe clicks. The key binding labels are in Chinese with key hints.

Import the ZIP into HD2 Arsenal, enable the mod, keep MDL3 at highest priority and deploy. Disable other camera mods first. To uninstall, disable the mod and deploy again.

F10 toggles the camera. Move with I/J/K/L, rise with `[`, descend with `]`, rotate with the arrow keys and zoom with the mouse wheel. Use P to click a hovered IAS wardrobe item. Physical clicks can still fire weapons. Gameplay input remains active. Use on the ship for outfit inspection. Exit before changing scenes.

With Freecam active, press F6 to save or F7 to load. Use Up/Down to select one of ten slots and P to confirm. Press P again to overwrite. Either preset shortcut cancels the menu. The picker requires MDL3.gui (dev.41+) and its native font service. Presets store world position, yaw, pitch and vertical FOV across restarts. Load only in the same scene.

The left panel shows the current controls each time you enter Freecam. Press `\` to hide or restore it independently of the preset menu. This shortcut can be rebound in MDL3.

To restore the 14 defaults, enable **Reset keys** under MDL3 mod options and apply. Freecam tries to clear individual overrides in place. If MDL3 lacks the required API, defaults take effect immediately but the binding menu needs a game restart. To clear just one override, right-click its binding row in MDL3 before using Reset keys.

Credits and references include Goose's War Journalist for camera handling, the MDL3 team and the authors of Battlefield 5 Hit and Kill Feedback, Integrated HUD and NarrowHUD for API examples. Most of the Lua code was generated with AI. Feature direction and in-game testing were provided by the project owner.

## 中文说明

在 Arsenal 导入 Freecam-MDL3-1.2.2.zip，停用旧版 Freecam、Camera Probe 和其他镜头包。仅依赖 MDL3，保持其最高优先级。已有按键绑定沿用原 ID。

默认 F10 开关。I/K 前后，J/L 左右，`[` 上升、`]` 下降，方向键旋转，滚轮缩放。开启期间 F10 也保留为紧急退出。MDL 原生按键绑定菜单中的 Freecam 分组提供 14 项绑定，移动和旋转应选持续按住。避免重复绑定或占用 F4、P、F10。旧版兼容菜单若将 F6 或 F7 用于开关，对应预设键改用 F8。

每次进入自由镜头，左侧自动显示当前键位。按反斜杠 `\` 隐藏或恢复面板，可在 MDL3 中改键。右侧预设菜单独立显示。

自由镜头开启后，按 F6 保存或 F7 读取。用上下方向键循环选择 10 个槽位，按 P 确认，覆盖已有镜头需再按一次 P。再按任一预设键取消。菜单期间镜头冻结，P 暂停模拟 IAS 点击。菜单需要 MDL3 dev.41 以上的 GUI 和原生字体服务。

世界坐标、朝向和垂直视野角保存在 `%APPDATA%\Arrowhead\Helldivers2\ias_freecam_presets.txt`，重启后保留，每槽读取最后一条完整有效记录。只在相同场景读取，预设不会跟随角色移动。若镜头出现在场景外，按 F10 退出。

P 键模拟点击（仅适配IAS）。在 F4 里将鼠标移到目标上，按 P 再松开确认。只向 IAS 补充左键状态，不发送系统鼠标事件。左键仍可能开枪。角色移动键仍有效，罗盘仍可能随鼠标转动。

若 MDL3 未提供绑定查询接口，Freecam 会只读 MDL.cfg 中本模组的已保存键位，约每秒刷新一次。未读取到自定义键时显示默认键。MDL3 自绘的右侧栏仍可能显示英文名。

MDL3 设置 → MOD 设置 → Freecam → 恢复默认键位，开启并应用后自动复位。操作会退出自由镜头，重置本模组 14 个键位，保留镜头预设。优先逐项清除自定义绑定。若加载器缺少接口，默认键立即生效，需重启游戏刷新绑定菜单后再改键。仅需恢复单项时，可直接在 MDL3 绑定菜单右键点击对应按键行。日志在 `%APPDATA%\Arrowhead\Helldivers2\ias_freecam.log`，兼容模式在同目录的 `ias_freecam_profile.txt` 保存组号。

停用并重新部署即可移除。

## 构建与版本

使用 Python 3.9 以上版本运行 `python build.py --dev 1` 生成 .dev01 测试包。后续测试递增编号，保留源码版本号。构建不会覆盖已有包。每个独立改动单独提交，整批实测通过后再更新正式版本、运行 `python build.py` 并打标签。
