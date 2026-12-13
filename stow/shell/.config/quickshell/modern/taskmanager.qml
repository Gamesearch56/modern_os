//@ pragma AppId modern.taskmanager
// ModernOS Taskmanager, its own process (scripts/modern-taskmanager starts
// it with `qs -p`), so it still opens when the shell is busy or stuck.
// It loads only its window, never the bar, lock screen or panels.
import Quickshell
import "Modules/TaskManager" as TaskManagerMod

ShellRoot {
    settings.watchFiles: false

    TaskManagerMod.Module {}
}
