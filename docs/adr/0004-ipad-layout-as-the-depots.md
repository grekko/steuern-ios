# 0004: The app runs natively on iPad with the Depot-App's layout

Date: 2026-12-19. Status: accepted. Decided by the Main Operator, who asked for every Hotwire Native iOS app to use the Depot-App's iPad layout (Depot-App ADRs 0005 to 0010). Supersedes `docs/spec/decisions.md` decision 2 (iPhone only) and open question 5 (no iPad).

## Decision

- **Native on iPad.** The app and the Fällig-Widget are `TARGETED_DEVICE_FAMILY 1,2`. The app allows all four orientations on iPad; the iPhone stays portrait only. No `UIRequiresFullScreen`, no `sizeRestrictions`: on iPadOS 26 the iPad's own multitasking setting decides the window, and the app is resizable (Depot-App ADR 0005 checked that neither key helps).
- **Tabs at the top on iPad, no sidebar.** `mode = .tabBar` on our own `UITabBarController` (ADR 0003) already gives the bottom bar on iPhone and the top bar on iPad in a regular width; nothing to add.
- **No badge dot.** The Depot's dot on its Status tab exists because iPad's top tab bar draws neither badges nor tab images. Steuern's tabs carry no badge, so it stays out.
- **The title moves to the leading edge on iPad** (`navigationItem.style = .editor` in `PageViewController`), since the top tab bar takes the bar's centre.
- **Sheets are centred panels on iPad.** Hotwire's modals and the Widget-Zugang sheet use UIKit's default page sheet, which iPad centres; the Safari sheet sets `.pageSheet` already. Nothing changes.

Left out, since Steuern has none: the Status tab and the Menü-Sheet (Depot-App ADR 0010).
