/*******************************************************************************
* RetEdit — macOS transparent titlebar helper.
*
* Objective-C++ (compiled as .mm): makes the native window's titlebar
* transparent with full-size content, so the CRT fills the window to the top
* edge and the traffic-light buttons float over it. Called from main.cpp via
* an extern "C" declaration (Obj-C syntax cannot live in the C++ TU).
*
* Belt-and-braces: TerminalWindow.qml sets Qt::ExpandedClientAreaHint (the
* supported way for Qt to own NSWindowStyleMaskFullSizeContentView), but Qt
* 6.12 has proven flaky about keeping the bit after its own flag
* recomputation, so we also re-assert the mask here — qView's workaround —
* and log the resulting state for debugging.
*
* This file is part of RetEdit. RetEdit is free software: you can
* redistribute it and/or modify it under the terms of the GNU General
* Public License as published by the Free Software Foundation, either
* version 3 of the License, or (at your option) any later version.
*******************************************************************************/
#import <AppKit/AppKit.h>

extern "C" void retditEnableTransparentTitlebar(void *nsview)
{
    NSView *view = static_cast<NSView*>(nsview);
    NSWindow *nsw = view ? view.window : nil;
    if (!nsw) {
        return;
    }
    nsw.titlebarAppearsTransparent = YES;
    nsw.titleVisibility = NSWindowTitleHidden;

    // qView-style workaround: re-assert the mask, then restore the frame
    // (changing the style mask makes AppKit resize the window).
    if (!(nsw.styleMask & NSWindowStyleMaskFullSizeContentView)) {
        NSRect originalFrame = nsw.frame;
        nsw.styleMask |= NSWindowStyleMaskFullSizeContentView;
        [nsw setFrame:originalFrame display:YES];
    }
}