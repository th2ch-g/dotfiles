import AppKit
import Carbon

let hiragana = "com.google.inputmethod.Japanese.base"
let settings = "x-apple.systempreferences:com.apple.Keyboard-Settings.extension?InputSources"

func fail(_ message: String) -> Never {
    fputs("Google Japanese Input: \(message)\n", stderr)
    exit(1)
}

func source(enabledOnly: Bool) -> TISInputSource? {
    let filter = [kTISPropertyInputSourceID as String: hiragana] as CFDictionary
    let list = TISCreateInputSourceList(filter, !enabledOnly)?.takeRetainedValue()
    return (list as? [TISInputSource])?.first
}

func waitFor<T>(_ message: String, _ check: () -> T?) -> T {
    let deadline = ProcessInfo.processInfo.systemUptime + 5
    repeat {
        if let result = check() { return result }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
    } while ProcessInfo.processInfo.systemUptime < deadline
    fail(message)
}

typealias Element = AXUIElement

func attribute(_ node: Element, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(node, key as CFString, &value)
    return value
}

func elements(_ node: Element, _ key: String = kAXChildrenAttribute) -> [Element] {
    attribute(node, key) as? [Element] ?? []
}

func text(_ node: Element, _ key: String) -> String {
    attribute(node, key) as? String ?? ""
}

func descendant(_ node: Element, matching test: (Element) -> Bool) -> Element? {
    if test(node) { return node }
    for child in elements(node) {
        if let match = descendant(child, matching: test) { return match }
    }
    return nil
}

func press(_ labels: [String], in node: Element) {
    let button = descendant(node) {
        text($0, kAXRoleAttribute) == kAXButtonRole &&
            (labels.contains(text($0, kAXDescriptionAttribute)) || labels.contains(text($0, kAXTitleAttribute)))
    }
    guard let button = button, attribute(button, kAXEnabledAttribute) as? Bool == true,
          AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    else { fail("Could not press \(labels[0]) in System Settings.") }
}

func sheet(_ node: Element) -> Element? {
    elements(node).first { text($0, kAXRoleAttribute) == kAXSheetRole }
}

func selectRow(_ picker: Element, _ names: [String]) {
    let tables = elements(picker).flatMap { elements($0) }.filter { text($0, kAXRoleAttribute) == kAXTableRole }
    func matches(_ row: Element) -> Bool {
        elements(row).flatMap { elements($0) }.contains {
            names.contains(text($0, kAXValueAttribute)) && attribute($0, kAXEnabledAttribute) as? Bool == true
        }
    }
    let (table, row): (Element, Element) = waitFor("Missing row: \(names[0])") {
        for table in tables {
            if let row = elements(table, kAXRowsAttribute).first(where: matches) { return (table, row) }
        }
        return nil
    }
    guard AXUIElementSetAttributeValue(table, kAXSelectedRowsAttribute as CFString, [row] as CFArray) == .success,
          elements(table, kAXSelectedRowsAttribute) == [row], matches(row)
    else { fail("Could not verify the selection of \(names[0]).") }
}

func addHiragana() {
    guard source(enabledOnly: false) != nil else {
        fail("Google Japanese Input is unavailable. If just installed, restart and retry --google-ime.")
    }
    guard NSWorkspace.shared.open(URL(string: settings)!) else { fail("Could not open Input Sources.") }
    guard AXIsProcessTrusted() else {
        fail("Add Hiragana (Google) manually or grant Accessibility access to the invoking app and retry.")
    }
    let editor: Element = waitFor("Could not open the Input Sources editor.") {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first
        else { return nil }
        let windows = elements(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute)
        guard let window = windows.first, let editor = sheet(window), sheet(editor) == nil,
              descendant(editor, matching: { ["All Input Sources", "すべての入力ソース"].contains(text($0, kAXDescriptionAttribute)) }) != nil
        else { return nil }
        return editor
    }
    press(["Add", "追加"], in: editor)
    let picker = waitFor("Could not open the input source list.") { sheet(editor) }
    selectRow(picker, ["Japanese", "日本語"])
    selectRow(picker, ["Hiragana (Google)", "ひらがな (Google)"])
    press(["Add", "追加"], in: picker)
    waitFor("Hiragana (Google) was not enabled.") { () -> Void? in
        sheet(editor) == nil && source(enabledOnly: true) != nil ? () : nil
    }
    press(["Done", "完了"], in: editor)
}

if source(enabledOnly: true) == nil { addHiragana() }
waitFor("Could not select Hiragana (Google).") { () -> Void? in
    guard let input = source(enabledOnly: true), TISSelectInputSource(input) == noErr,
          let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
          let id = TISGetInputSourceProperty(current, kTISPropertyInputSourceID),
          Unmanaged<CFString>.fromOpaque(id).takeUnretainedValue() as String == hiragana
    else { return nil }
    return ()
}
