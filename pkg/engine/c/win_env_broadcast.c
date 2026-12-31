/* win_env_broadcast: notify running Windows applications that the
 * persisted environment changed, so newly launched processes pick up
 * the new HKCU\Environment / HKLM ...\Environment values.
 *
 * `blood_win_env_broadcast` sends a WM_SETTINGCHANGE broadcast with
 * lParam "Environment" (the documented way for a process that edits
 * the registry environment keys to tell the shell and other top-level
 * windows to re-read them). Returns 0 on success (or when the
 * broadcast simply timed out on a hung listener -- the registry write
 * itself already succeeded) and 1 on non-Windows platforms, where the
 * call is a no-op so this single source compiles and links cleanly on
 * Linux (glibc and static musl), macOS, and Windows alike.
 */
#include <stdint.h>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>

int32_t blood_win_env_broadcast(void) {
    /* SMTO_ABORTIFHUNG: do not block forever on a hung top-level
     * window; a 5 second timeout bounds the broadcast. */
    LRESULT result = SendMessageTimeoutW(HWND_BROADCAST, WM_SETTINGCHANGE,
                                         (WPARAM)0, (LPARAM)L"Environment",
                                         SMTO_ABORTIFHUNG, 5000u, NULL);
    (void)result;
    return 0;
}
#else
int32_t blood_win_env_broadcast(void) { return 1; }
#endif
