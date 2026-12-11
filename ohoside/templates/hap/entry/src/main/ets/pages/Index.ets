import hilog from '@ohos.hilog';
import common from '@ohos.app.ability.common';
import display from '@ohos.display';
// Force-load the NAPI module so XComponent's libraryname can find it.
import lclbridge from 'liblclbridge.so';

const INPUT_ID: string = 'lclInput';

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

  aboutToAppear(): void {
    // Density first: the Pascal form lays its UI out in dp and starts building
    // as soon as the surface is created.
    passDensity();
    passFilesDir(getContext(this));

    lclbridge.setInputSink((want: number, x: number, y: number, w: number,
                            h: number, fs: number, multi: number, text: string) => {
      if (want === 0) {
        this.inputOn = false;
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
      this.inputOn = true;
      // Give the component a frame to appear before asking for focus.
      setTimeout(() => {
        try {
          this.getUIContext().getFocusController().requestFocus(INPUT_ID);
          const end: number = this.inputText.length;
          if (this.imulti) {
            this.tac.caretPosition(end);
          } else {
            this.itc.caretPosition(end);
          }
        } catch (e) {
          hilog.error(0x3200, 'LclInput',
            'requestFocus threw: ' + JSON.stringify(e));
        }
      }, 60);
    });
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
        .opacity(0.01)
        .borderWidth(0)
        .borderRadius(0)
        .padding({ left: 4, right: 4, top: 4, bottom: 4 })
        .copyOption(CopyOptions.None)
        .selectionMenuHidden(true)
        .focusable(true)
        .onChange((value: string) => {
          this.pushText(value);
        })
        // Mirror the caret / selection into the LCL control.  LCL paints the
        // text itself, so the overlay must not be the only one that knows where
        // the caret is: without this the control's insertion point never moved
        // (arrow keys, Home/End and taps inside the text all looked broken).
        .onTextSelectionChange((start: number, end: number) => {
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
        .opacity(0.01)
        .borderWidth(0)
        .borderRadius(0)
        .padding({ left: 4, right: 4, top: 4, bottom: 4 })
        .copyOption(CopyOptions.None)
        .selectionMenuHidden(true)
        .focusable(true)
        .onChange((value: string) => {
          this.pushText(value);
        })
        .onTextSelectionChange((start: number, end: number) => {
          lclbridge.setFieldSelection(start, end);
        })
        .onSubmit(() => {
          this.inputOn = false;
          lclbridge.inputDone();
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
        .backgroundColor('#FFFFFF')
        .onLoad(() => {
          hilog.info(0x3200, 'LclBridge', 'XComponent onLoad: LCL bridge ready');
          probeBridge();
        })
        .onAreaChange((_old: Area, now: Area) => {
          hilog.info(0x3200, 'LclInput',
            'xcomp vp=' + now.width + 'x' + now.height);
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
  }
}
