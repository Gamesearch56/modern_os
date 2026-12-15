.pragma library

// The icon for each command of the file manager's context menu.
const icons = {
    open: "document-open", edit: "document-edit", openDisk: "document-open", storage: "drive-harddisk", extract: "archive-extract",
    zip: "archive-insert", location: "folder-open", tab: "tab-new", window: "window-new",
    rename: "edit-rename", copy: "edit-copy", cut: "edit-cut", paste: "edit-paste", props: "document-properties",
    trash: "user-trash", delete: "edit-delete", restore: "edit-undo", empty: "user-trash",
    connect: "network-connect", rescan: "view-refresh-symbolic", reload: "view-refresh-symbolic", clearRecent: "edit-clear",
    newFolder: "folder-new", newFile: "document-new", closeOthers: "window-close", eject: "media-eject",
    openWith: "system-run", print: "document-print", openPhone: "document-open", phoneSettings: "phone"
};

function of(id) {
    return String(icons[id] || "");
}
