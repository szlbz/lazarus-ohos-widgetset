import hilog from '@ohos.hilog';
import common from '@ohos.app.ability.common';
import display from '@ohos.display';
import picker from '@ohos.file.picker';
import fileIo from '@ohos.file.fs';
import promptAction from '@ohos.promptAction';
// Force-load the NAPI module so XComponent's libraryname can find it.
import lclbridge from 'liblclbridge.so';

const INPUT_ID: string = 'lclInput';
const ROOT_ID: string = 'lclRoot';

function probeBridge(): void {
  try {
    const r: string = lclbridge.probe();
    hilog.info(0x3200, 'LclBridge', 'probe result: %{public}s', r);
  } catch (e) {
    hilog.error(0x3200, 'LclBridge', 'probe failed: %{public}s', JSON.stringify(e));
  }
}

function passDensity(): void {
  try {
    const d: number = display.getDefaultDisplaySync().densityPixels;
    lclbridge.setDensity(d);
    hilog.info(0x3200, 'LclBridge', 'density ok');
  } catch (e) {
    hilog.error(0x3200, 'LclBridge', 'setDensity failed: %{public}s', JSON.stringify(e));
  }
}

function passFilesDir(ctx: Context): void {
  try {
    const abilityCtx = ctx as common.UIAbilityContext;
    lclbridge.setFilesDir(abilityCtx.filesDir);
    hilog.info(0x3200, 'LclBridge', 'filesDir: %{public}s', abilityCtx.filesDir);
  } catch (e) {
    hilog.error(0x3200, 'LclBridge', 'setFilesDir failed: %{public}s', JSON.stringify(e));
  }
}

// On a 2in1 / PC window the system does not raise the soft keyboard by itself.
// showSoftKeyboard() would fix that but it needs ohos.permission.
// INPUT_METHOD_CONTROLLER, which is system_basic - a normal app gets error 201.
// A phone raises the keyboard as soon as the overlay takes focus, and in PC
// mode a hardware keyboard is attached, so leave it alone.

@Entry
@Component
struct Index {
  // Text input overlay: LCL paints its own edit controls, so the platform IME
  // has nothing to attach to.  This TextInput/TextArea is moved on top of the
  // LCL control that currently has focus; whatever is typed here is mirrored
  // into the LCL control through setFieldText().
  //
  // The overlay itself is fully transparent (background, text and border).  Any
  // visible styling is impossible to align perfectly: ArkUI adds its own
  // default content padding, so a painted overlay sits a few dp off the LCL
  // control and the control's own text peeks out from under it (ghosting).
  // Keeping it invisible means LCL remains the only thing that renders text -
  // and that includes its own blinking caret.
  @State inputOn: boolean = false;
  @State inputText: string = '';
  @State ix: number = 0;
  @State iy: number = 0;
  @State iw: number = 0;
  @State ih: number = 0;
  @State ifs: number = 16;
  @State imulti: boolean = false;

  // ArkUI fires onChange once when the component is mounted with its initial
  // text.  Comparing against the text the overlay was opened with filters that
  // echo out without the old "ignore everything for 120ms" window, which used
  // to swallow the first keystrokes of a fast typist.
  private baseText: string = '';

  // Focusing a TextInput selects its whole content, which shows up as a grey
  // block over the LCL control's own rendering.  Collapse the selection by
  // parking the caret at the end once the overlay owns the focus.
  private itc: TextInputController = new TextInputController();
  private tac: TextAreaController = new TextAreaController();

  // Pascal pushes the caret/selection back after the mouse moved it inside the
  // LCL control (the overlay is hit-transparent now, so LCL - not the platform
  // editor - owns clicks).  Applying that programmatically fires
  // onTextSelectionChange again; without this flag the two sides would echo
  // each other forever.
  private suppressSel: boolean = false;
  // Set from the overlay's onBlur.  The mouse path only re-requests focus when
  // the platform editor really lost it (see want === 2).
  private lostFocus: boolean = false;
  // The selection we last applied from Pascal.  ArkUI reports it back through
  // onTextSelectionChange (possibly a frame later, after suppressSel was
  // cleared again); without this check it would overwrite the LCL selection
  // the user just dragged out with the overlay's previous caret.
  private appliedSelStart: number = -1;
  private appliedSelEnd: number = -1;
  // Latest selection the platform editor reported, regardless of who caused
  // it.  Ctrl+C/X/V act on this, so it has to be kept even while suppressSel
  // or the appliedSel* comparison filters the sync back into LCL.
  private curSelStart: number = 0;
  private curSelEnd: number = 0;
  // ArkUI's TextInput does not implement Ctrl+C/X/V by itself on this device
  // (nor Ctrl+A), so the overlay drives the system clipboard through
  // @ohos.pasteboard.  Ctrl is tracked here across the key down/up pair.
  private ctrlDown: boolean = false;
  private shiftDown: boolean = false;
  // Pascal 在 want=1 之后紧接着用 want=2 推来真实选区；组件挂载前控制器
  // 调不动，所以先记下，等 want=1 的 60ms 定时器里一起应用。
  private openSelStart: number = -1;
  private openSelEnd: number = -1;

  private resetMods(): void {
    this.ctrlDown = false;
    this.shiftDown = false;
  }

  // 覆盖层收起后把焦点还给页面根容器，否则硬件键盘的 Tab/空格/回车没有
  // 接收者（XComponent 本身 focusable(false)）。
  private focusRoot(): void {
    setTimeout(() => {
      if (this.inputOn) {
        return;
      }
      try {
        this.getUIContext().getFocusController().requestFocus(ROOT_ID);
      } catch (e) {
      }
    }, 60);
  }

  aboutToAppear(): void {
    // Density first: the Pascal form lays its UI out in dp and starts building
    // as soon as the surface is created.
    passDensity();
    passFilesDir(getContext(this));

    // PDF/OFD 导出成功后 native 只给文件名；这里弹系统保存面板，让用户
    // 选“文档”等用户目录，再把沙箱副本写过去。
    lclbridge.setSaveSink((fileName: string) => {
      this.saveReportToUser(fileName);
    });

    lclbridge.setInputSink((want: number, x: number, y: number, w: number,
                            h: number, fs: number, multi: number, text: string) => {
      if (want === 0) {
        this.inputOn = false;
        this.resetMods();
        this.focusRoot();
        return;
      }
      if (want === 2) {
        // 记录最新的期望选区（want=1 的挂载定时器会用到）
        this.openSelStart = x;
        this.openSelEnd = y;
        // "Sync only": LCL already handled a mouse click / drag / key itself
        // and now hands over the resulting text and selection.  x/y carry the
        // selection offsets (UTF-16 code units) in this mode, not coordinates.
        const textChanged: boolean = text !== this.baseText;
        if (textChanged) {
          this.baseText = text;
          this.inputText = text;
        }
        const s: number = x;
        const e: number = y;
        this.suppressSel = true;
        setTimeout(() => {
          try {
            // Clicking the surface may have moved ArkUI focus to the
            // XComponent, so take it back before serving the next keystroke.
            // Only when it was actually lost: a needless requestFocus pops the
            // soft keyboard up on every click.
            if (this.lostFocus) {
              this.getUIContext().getFocusController().requestFocus(INPUT_ID);
            }
            this.appliedSelStart = s;
            this.appliedSelEnd = e;
            if (this.imulti) {
              this.tac.setTextSelection(s, e);
            } else {
              this.itc.setTextSelection(s, e);
            }
          } catch (err) {
          }
          // Clearing this right after setTextSelection is too early: when the
          // text itself changed in this same call, ArkUI re-lays the component
          // and reports one more selection change a frame later.  That report
          // carries the *old* range (e.g. the 8-char cut we just removed) and
          // was being forwarded back to LCL, overwriting the selection the
          // operation had just established - a cut followed by a quick paste
          // then replaced the wrong span and ate following text.  Hold the
          // guard for a couple of frames instead.
          setTimeout(() => {
            this.suppressSel = false;
          }, 80);
        }, textChanged ? 60 : 0);
        return;
      }
      this.ix = px2vp(x);
      this.iy = px2vp(y);
      this.iw = px2vp(w);
      this.ih = px2vp(h);
      // LCL draws with |Font.Height| physical pixels per em.
      this.ifs = px2vp(fs);
      this.imulti = multi === 1;
      this.baseText = text;
      this.inputText = text;
      this.openSelStart = -1;
      this.openSelEnd = -1;
      this.inputOn = true;
      // Give the component a frame to appear before asking for focus.
      setTimeout(() => {
        try {
          this.getUIContext().getFocusController().requestFocus(INPUT_ID);
          let s: number = this.inputText.length;
          let e: number = s;
          if (this.openSelStart >= 0) {
            s = Math.min(this.openSelStart, this.inputText.length);
            e = Math.min(this.openSelEnd, this.inputText.length);
          }
          this.appliedSelStart = s;
          this.appliedSelEnd = e;
          if (this.imulti) {
            this.tac.setTextSelection(s, e);
          } else {
            this.itc.setTextSelection(s, e);
          }
        } catch (e) {
          hilog.error(0x3200, 'LclInput',
            'requestFocus threw: ' + JSON.stringify(e));
        }
      }, 60);
    });
  }

  // PDF/OFD 已导出到沙箱 files 目录后由 native 通知。弹系统保存面板让用户
  // 选“文档”目录（Picker 对接 FilePicker，无需申请权限），再把沙箱副本
  // 写到用户选中的 URI。沙箱原文件保留不动。
  private saveReportToUser(fileName: string): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    const sandboxPath: string = ctx.filesDir + '/' + fileName;
    const isPdf: boolean = fileName.endsWith('.pdf');
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [fileName];
    options.fileSuffixChoices = [isPdf ? 'PDF文档|.pdf' : 'OFD文档|.ofd'];
    try {
      const docPicker = new picker.DocumentViewPicker(ctx);
      docPicker.save(options).then((uris: string[]) => {
        if (uris.length === 0) {
          return;
        }
        const uri: string = uris[0];
        hilog.info(0x3200, 'LclSave', 'picker uri: %{public}s', uri);
        // 官方建议不要在 Picker 回调里直接操作 URI；挪到下一轮事件循环。
        setTimeout(() => {
          try {
            const st = fileIo.statSync(sandboxPath);
            hilog.info(0x3200, 'LclSave', 'sandbox size=%{public}d', st.size);
            const src = fileIo.openSync(sandboxPath, fileIo.OpenMode.READ_ONLY);
            let data: ArrayBuffer = new ArrayBuffer(0);
            try {
              data = new ArrayBuffer(st.size);
              const got = fileIo.readSync(src.fd, data);
              hilog.info(0x3200, 'LclSave', 'readSync=%{public}d', got);
            } finally {
              fileIo.closeSync(src);
            }
            // Picker 已预创建空文件；该机型上 READ_WRITE 打开会报 13900002，
            // 用 CREATE|TRUNC 直接覆盖写入。
            const file = fileIo.openSync(uri,
              fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
            let written: number = 0;
            try {
              written = fileIo.writeSync(file.fd, data);
            } finally {
              fileIo.closeSync(file);
            }
            // 注意：Picker 的 file://docs URI 不支持 statSync（会报 13900002），
            // 只以 writeSync 的返回字节数为准，不要对它再 stat。
            hilog.info(0x3200, 'LclSave', 'wrote=%{public}d of %{public}d',
              written, data.byteLength);
            if (written === data.byteLength) {
              promptAction.showToast({ message: fileName + ' 已保存到用户目录（' + written + ' 字节）' });
            } else {
              promptAction.showToast({ message: '写入不完整：' + written + '/' + data.byteLength });
            }
          } catch (e) {
            hilog.error(0x3200, 'LclSave', 'write failed: %{public}s', JSON.stringify(e));
            promptAction.showToast({ message: '保存失败：' + JSON.stringify(e) });
          }
        }, 0);
      }).catch((e: Error) => {
        hilog.error(0x3200, 'LclSave', 'picker failed: %{public}s', JSON.stringify(e));
      });
    } catch (e) {
      hilog.error(0x3200, 'LclSave', 'picker threw: %{public}s', JSON.stringify(e));
    }
  }

  // ---- clipboard -------------------------------------------------------
  // Copy/cut/paste/select-all run on the Pascal side (lclbridge.clipOp): the
  // text belongs to LCL and its SelText is UTF-8 aware, whereas rebuilding the
  // string here and pushing it back went through onChange -> setFieldText and
  // silently lost edits.  The platform pasteboard is not used because this
  // device rejects writes (27787277).

  /** Shift/Ctrl/Tab、剪贴板组合键与按钮激活键；返回 true 表示已消费。 */
  private handleKey(e: KeyEvent): boolean {
    if (e.keyCode === 2047 || e.keyCode === 2048) {
      this.shiftDown = (e.type === 0);
      return false;
    }
    if (e.keyCode === 2072 || e.keyCode === 2073) {
      this.ctrlDown = (e.type === 0);
      return false;
    }
    if (e.keyCode === 2049) {
      // ArkUI 的 TextInput 自己不吃 Tab，系统会拿它做焦点导航；这里拦下来
      // 转发给 LCL 移动焦点（Shift+Tab 用负值表示反向）。
      if (e.type === 0) {
        lclbridge.sendKey(this.shiftDown ? -2049 : 2049);
      }
      return true;
    }
    // 覆盖层收起时（焦点在 Button 等非文本控件上）空格/回车激活按钮。
    if (!this.inputOn && (e.keyCode === 2050 || e.keyCode === 2054)) {
      if (e.type === 0) {
        lclbridge.sendKey(e.keyCode);
      }
      return true;
    }
    if (this.ctrlDown && e.type === 0) {
      // 0 = select all, 1 = copy, 2 = cut, 3 = paste
      if (e.keyCode === 2017) {
        lclbridge.clipOp(0);
        return true;
      }
      if (e.keyCode === 2019) {
        lclbridge.clipOp(1);
        return true;
      }
      if (e.keyCode === 2040) {
        lclbridge.clipOp(2);
        return true;
      }
      if (e.keyCode === 2038) {
        lclbridge.clipOp(3);
        return true;
      }
      // 其它 Ctrl 组合交回系统处理（例如 Ctrl+Z）。
    }
    return false;
  }

  private pushText(value: string): void {
    if (value === this.baseText) {
      return;
    }
    this.baseText = value;
    this.inputText = value;
    lclbridge.setFieldText(value);
  }

  @Builder
  overlayInput() {
    if (this.imulti) {
      TextArea({ text: this.inputText, controller: this.tac })
        .id(INPUT_ID)
        .position({ x: this.ix, y: this.iy })
        .width(this.iw)
        .height(this.ih)
        .fontSize(this.ifs)
        // Fully invisible: the platform IME needs a real text component to
        // attach to, but LCL already paints (and measures) the text itself.
        // Any visible styling here is misaligned by ArkUI's own padding, and
        // would double-render on top of the LCL control.
        .fontColor(Color.Transparent)
        .caretColor(Color.Transparent)
        .placeholderColor(Color.Transparent)
        .selectedBackgroundColor(Color.Transparent)
        .backgroundColor(Color.Transparent)
        // Per-attribute transparency is not enough: the IME composition text
        // and the selection menu paint with their own colours.  Fading the
        // whole component keeps it perfectly invisible while still giving the
        // platform IME a real editor to attach to.
        // 0.01 仍会漏出系统选区手柄（白色小圆点，按 ArkUI 自己的文本布局
        // 定位，与 LCL 的字符宽度不一致，位置必然错开）。手柄绘制在组件
        // 之上且颜色不可配置，只能让整个组件彻底不绘制来一并隐藏它。
        .opacity(0)
        .borderWidth(0)
        .borderRadius(0)
        .padding({ left: 4, right: 4, top: 4, bottom: 4 })
        // Copy/paste has to stay available: Ctrl+C/X/V land in this editor and
        // are mirrored into LCL.  CopyOptions.None disabled them outright.
        // The menu stays hidden because the component is invisible.
        .copyOption(CopyOptions.LocalDevice)
        .selectionMenuHidden(true)
        // Clicks must go *through* the overlay to the LCL surface.  The
        // platform editor has its own padding and font grid, so a click it
        // translates into an offset lands on the neighbouring character when
        // LCL applies it; worse, it swallowed drags entirely, which is why
        // selecting text with the mouse did nothing.  LCL positions its own
        // caret (TCDEdit.MouseDown/Move) - it just has to receive the event.
        // HitTestMode.None: the component is excluded from hit testing, so
        // the click falls through to the XComponent (the LCL surface).
        // "Transparent" is NOT that - it still consumes the event itself.
        .hitTestBehavior(HitTestMode.None)
        .focusable(true)
        .onFocus(() => {
          this.lostFocus = false;
        })
        .onBlur(() => {
          this.lostFocus = true;
        })
        .onChange((value: string) => {
          this.pushText(value);
        })
        .onKeyEvent((e: KeyEvent) => {
          return this.handleKey(e);
        })
        // Mirror the caret / selection into the LCL control.  LCL paints the
        // text itself, so the overlay must not be the only one that knows where
        // the caret is: without this the control's insertion point never moved
        // (arrow keys, Home/End and taps inside the text all looked broken).
        .onTextSelectionChange((start: number, end: number) => {
          this.curSelStart = start;
          this.curSelEnd = end;
          if (this.suppressSel) {
            return;
          }
          if (start === this.appliedSelStart && end === this.appliedSelEnd) {
            return;
          }
          lclbridge.setFieldSelection(start, end);
        })
    } else {
      TextInput({ text: this.inputText, controller: this.itc })
        .id(INPUT_ID)
        .position({ x: this.ix, y: this.iy })
        .width(this.iw)
        .height(this.ih)
        .fontSize(this.ifs)
        .fontColor(Color.Transparent)
        .caretColor(Color.Transparent)
        .placeholderColor(Color.Transparent)
        .selectedBackgroundColor(Color.Transparent)
        .backgroundColor(Color.Transparent)
        // Per-attribute transparency is not enough: the IME composition text
        // and the selection menu paint with their own colours.  Fading the
        // whole component keeps it perfectly invisible while still giving the
        // platform IME a real editor to attach to.
        // 0.01 仍会漏出系统选区手柄（白色小圆点，按 ArkUI 自己的文本布局
        // 定位，与 LCL 的字符宽度不一致，位置必然错开）。手柄绘制在组件
        // 之上且颜色不可配置，只能让整个组件彻底不绘制来一并隐藏它。
        .opacity(0)
        .borderWidth(0)
        .borderRadius(0)
        .padding({ left: 4, right: 4, top: 4, bottom: 4 })
        // Copy/paste has to stay available: Ctrl+C/X/V land in this editor and
        // are mirrored into LCL.  CopyOptions.None disabled them outright.
        .copyOption(CopyOptions.LocalDevice)
        .selectionMenuHidden(true)
        // See the TextArea above: clicks and drags belong to LCL.
        .hitTestBehavior(HitTestMode.None)
        .focusable(true)
        .onFocus(() => {
          this.lostFocus = false;
        })
        .onBlur(() => {
          this.lostFocus = true;
        })
        .onChange((value: string) => {
          this.pushText(value);
        })
        .onKeyEvent((e: KeyEvent) => {
          return this.handleKey(e);
        })
        .onTextSelectionChange((start: number, end: number) => {
          this.curSelStart = start;
          this.curSelEnd = end;
          if (this.suppressSel) {
            return;
          }
          if (start === this.appliedSelStart && end === this.appliedSelEnd) {
            return;
          }
          lclbridge.setFieldSelection(start, end);
        })
        .onSubmit(() => {
          this.inputOn = false;
          this.resetMods();
          lclbridge.inputDone();
          this.focusRoot();
        })
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      XComponent({
        id: 'lcl_xcomponent',
        type: XComponentType.SURFACE,
        libraryname: 'lclbridge'
      })
        .width('100%')
        .height('100%')
        // Never take focus: the invisible text editor above must keep it, or the
        // next keystroke has no destination.  (Clicks still arrive here.)
        .focusable(false)
        .backgroundColor('#FFFFFF')
        .onLoad(() => {
          hilog.info(0x3200, 'LclBridge', 'XComponent onLoad: LCL bridge ready');
          probeBridge();
        })
        .onDestroy(() => {
          hilog.info(0x3200, 'LclBridge', 'XComponent onDestroy');
        })

      // The overlay must be able to take over the caret while it is on top,
      // otherwise the LCL form swallows the touch.
      if (this.inputOn) {
        this.overlayInput()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
    .id(ROOT_ID)
    .focusable(true)
    .onAppear(() => {
      this.focusRoot();
    })
    .onKeyEvent((e: KeyEvent) => {
      return this.handleKey(e);
    })
  }
}
