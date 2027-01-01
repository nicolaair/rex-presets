-- JavaScript for osascript: make the main window of Rex for Mac one point taller and put it back.
-- It calls the Accessibility API directly. System Events would also need the Automation permission.
-- The source is a string because a preset cannot tell where its own files are installed.
return [==[
ObjC.import('AppKit');
ObjC.import('ApplicationServices');
ObjC.bindFunction('AXUIElementCreateApplication', ['id', ['int']]);
ObjC.bindFunction('AXUIElementSetMessagingTimeout', ['int', ['id', 'float']]);
ObjC.bindFunction('AXUIElementCopyAttributeValue', ['int', ['id', 'id', 'id *']]);
ObjC.bindFunction('AXUIElementSetAttributeValue', ['int', ['id', 'id', 'id']]);
ObjC.bindFunction('AXValueGetValue', ['bool', ['id', 'int', 'void *']]);
ObjC.bindFunction('AXValueCreate', ['id', ['int', 'void *']]);

const CG_SIZE = 2;

function attribute(element, name) {
  const ref = Ref();
  return $.AXUIElementCopyAttributeValue(element, $(name), ref) === 0 ? ref[0] : undefined;
}

function getSize(win) {
  const value = attribute(win, 'AXSize');
  const data = $.NSMutableData.dataWithLength(16);
  if (!value || !$.AXValueGetValue(value, CG_SIZE, data.mutableBytes)) {
    throw new Error('cannot read the window size');
  }
  const size = $.NSValue.valueWithBytesObjCType(data.bytes, '{CGSize=dd}').sizeValue;
  return { width: size.width, height: size.height };
}

function setHeight(win, width, height) {
  const data = $.NSMutableData.dataWithLength(16);
  $.NSValue.valueWithSize($.NSMakeSize(width, height)).getValue(data.mutableBytes);
  $.AXUIElementSetAttributeValue(win, $('AXSize'), $.AXValueCreate(CG_SIZE, data.mutableBytes));
  return getSize(win).height;
}

function run() {
  if (!$.AXIsProcessTrusted()) {
    throw new Error('Rex has no Accessibility access');
  }
  const apps = $.NSRunningApplication
    .runningApplicationsWithBundleIdentifier('com.superlogical.rex').js;
  if (apps.length === 0) return 'skipped: Rex for Mac is not running here';
  const app = $.AXUIElementCreateApplication(apps[0].processIdentifier);
  $.AXUIElementSetMessagingTimeout(app, 1);
  const win = attribute(app, 'AXMainWindow');
  if (!win) return 'skipped: no main window';
  if (ObjC.unwrap(attribute(win, 'AXSubrole')) !== 'AXStandardWindow') {
    return 'skipped: not a standard window';
  }
  const fullScreen = attribute(win, 'AXFullScreen');
  if (fullScreen && ObjC.unwrap(fullScreen)) return 'skipped: full screen';
  // The user may be dragging the window edge.
  if (Number($.NSEvent.pressedMouseButtons) !== 0) return 'skipped: mouse button down';

  const before = getSize(win);
  let height;
  try {
    height = setHeight(win, before.width, before.height + 1);
    // A window that already fills the screen may refuse to grow.
    if (height === before.height) height = setHeight(win, before.width, before.height - 1);
    delay(0.04);
  } finally {
    for (let i = 0; i < 3 && setHeight(win, before.width, before.height) !== before.height; i++) {
      delay(0.05);
    }
  }
  if (getSize(win).height !== before.height) throw new Error('window height was not restored');
  return 'resized: ' + before.height + ' -> ' + height + ' -> ' + before.height;
}
]==]
