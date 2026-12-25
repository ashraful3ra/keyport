; KeyPort installer look: the dark KeyPort colors on the welcome page, finish
; page and page headers, with the artwork from scripts/make-win-art.py.

!define MUI_BGCOLOR "0B0F17"
!define MUI_TEXTCOLOR "E8EDF5"

!define MUI_FINISHPAGE_TITLE "KeyPort is ready"
!define MUI_FINISHPAGE_TEXT "KeyPort has been installed on your computer.$\r$\n$\r$\nSave your servers, connect in one click, and sync them end-to-end encrypted across your devices.$\r$\n$\r$\nFree and open source, by Ashraful Islam."
!define MUI_FINISHPAGE_RUN_TEXT "Open KeyPort now"
!define MUI_FINISHPAGE_LINK "github.com/ashraful3ra/keyport"
!define MUI_FINISHPAGE_LINK_LOCATION "https://github.com/ashraful3ra/keyport"
!define MUI_FINISHPAGE_LINK_COLOR "3EE3C8"

!define MUI_UNWELCOMEPAGE_TITLE "Uninstall KeyPort"
!define MUI_UNWELCOMEPAGE_TEXT "This removes KeyPort from your computer.$\r$\n$\r$\nYour saved hosts and keys stay in your user profile, and anything you synced stays in your sync account."

!macro customWelcomePage
  !insertmacro skipPageIfUpdated
  !define MUI_WELCOMEPAGE_TITLE "Welcome to KeyPort"
  !define MUI_WELCOMEPAGE_TEXT "Your keys. Your ports. Your servers.$\r$\n$\r$\nA free and open source SSH client with SFTP, port forwarding, a keychain, snippets, command history and end-to-end encrypted sync.$\r$\n$\r$\nClick Next to continue."
  !insertmacro MUI_PAGE_WELCOME
!macroend
