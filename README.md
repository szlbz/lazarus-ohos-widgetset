ohos使用极度大佬的fpc补丁（https://github.com/axcom/fpc4ohos)  
lazarus原有的widgetset只适合windows、linux和Macos，虽然鸿蒙可以通过Qt5Pas使用Qt，但对Qt版本有要求，且Qt还存在许可授权的风险，特创建了一个鸿蒙系统专用的widgetset  

---
**开发环境：**  
本仓库提供的fpc ohos补丁没用极度大佬提供的基线版，使用比较新的FPC（这个提交时间：2026-12-02 23:43:15 +01:00版本）   
- ohos fpc补丁的基线版本：c334a68d71957b5c263eb9765dc1b49f0a4c11c3  
https://gitlab.com/freepascal.org/fpc/source/-/tree/c334a68d71957b5c263eb9765dc1b49f0a4c11c3
```
patch.exe -p1 -d C:\xxx\fpcsrc < ohos-all.patch
```

- lazarus 4.8  
https://gitlab.com/freepascal.org/lazarus/lazarus/-/archive/lazarus_4_8/lazarus-lazarus_4_8.zip?ref_type=tags  

---

**ohos widgetset安装：**
- 首先给fpcsrc打补丁  
- 将lcl拷贝到lazarus目录，然后重构lazarus

---

这是在鸿蒙开发板（Purple Pi OH）截图：  
<img width="1920" height="1080" alt="00-启动页-SQLite增删改查" src="https://github.com/user-attachments/assets/203c4082-5321-46eb-b06a-ec829d47ee73" />
<img width="1920" height="1080" alt="01-第1页-标签与输入控件" src="https://github.com/user-attachments/assets/adb2c573-5310-4ed9-a8e9-2a5d14dd68a6" />
<img width="1920" height="1080" alt="02-第2页-按钮与选择控件" src="https://github.com/user-attachments/assets/2c7a7858-a020-497a-a7d3-757bdae7e210" />
<img width="1920" height="1080" alt="03-第3页-选择与调节控件" src="https://github.com/user-attachments/assets/e47e902b-00ed-45bf-bb0b-23687699571e" />
<img width="1920" height="1080" alt="04-第4页-列表框与树形控件" src="https://github.com/user-attachments/assets/29f218ce-c103-4346-ad4b-60f4f3756389" />
<img width="1920" height="1080" alt="05-第5页-面板工具栏与图形" src="https://github.com/user-attachments/assets/d628fccc-4b5e-4959-b8a6-6a704f6d7e87" /><img width="1920" height="1080" alt="06-第6页-编辑与掩码输入" src="https://github.com/user-attachments/assets/30bbd632-9472-4d60-8725-53f31423c3ae" />
<img width="1920" height="1080" alt="07-第7页-日历分组框与对话框" src="https://github.com/user-attachments/assets/502f2dfc-6038-4b74-93ba-d94acc068166" />
<img width="1920" height="1080" alt="08-第8页-页面容器PageControl" src="https://github.com/user-attachments/assets/9bfbb2d6-b79b-4543-ab75-9d8c3c2f27f2" />
<img width="1920" height="1080" alt="09-第9页-VirtualTreeView树" src="https://github.com/user-attachments/assets/a2bc35bc-8140-4a69-bb2e-24828f0ad033" />
<img width="1920" height="1080" alt="10-第10页-滚动容器" src="https://github.com/user-attachments/assets/34a6c64c-0b77-4c12-8424-58c313992d25" />
<img width="1960" height="1538" alt="拼版总览" src="https://github.com/user-attachments/assets/688e99b5-7930-4f7c-8d8f-f5344831698d" />

