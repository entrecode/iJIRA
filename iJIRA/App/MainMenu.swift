import AppKit

/// Baut die vollständige macOS-Hauptmenüleiste.
@MainActor
enum MainMenu {
    static func install(target: AppDelegate) {
        let main = NSMenu()

        // MARK: iJIRA
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: String(localized: "Über iJIRA"),
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        // Nur zeigen, wenn Sparkle konfiguriert ist — ein Eintrag, der nichts
        // tun kann, ist schlechter als keiner.
        if UpdaterController.shared.isAvailable {
            let updates = NSMenuItem(title: String(localized: "Nach Updates suchen …"),
                                     action: #selector(UpdaterController.checkForUpdates(_:)),
                                     keyEquivalent: "")
            updates.target = UpdaterController.shared
            appMenu.addItem(updates)
        }
        appMenu.addItem(.separator())
        let settings = NSMenuItem(title: String(localized: "Einstellungen …"),
                                  action: #selector(AppDelegate.openSettings(_:)),
                                  keyEquivalent: ",")
        settings.target = target
        appMenu.addItem(settings)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "iJIRA ausblenden"),
                        action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: String(localized: "Andere ausblenden"),
                                         action: #selector(NSApplication.hideOtherApplications(_:)),
                                         keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: String(localized: "Alle einblenden"),
                        action: #selector(NSApplication.unhideAllApplications(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "iJIRA beenden"),
                        action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        // MARK: Ablage
        let fileItem = NSMenuItem()
        main.addItem(fileItem)
        let fileMenu = NSMenu(title: String(localized: "Ablage"))
        let newIssue = NSMenuItem(title: String(localized: "Neues Issue …"),
                                  action: #selector(AppDelegate.newIssue(_:)), keyEquivalent: "n")
        newIssue.target = target
        fileMenu.addItem(newIssue)
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: String(localized: "Fenster schließen"),
                         action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileItem.submenu = fileMenu

        // MARK: Bearbeiten — Standard-Key-Equivalents über die Responder-Chain.
        let editItem = NSMenuItem()
        main.addItem(editItem)
        let editMenu = NSMenu(title: String(localized: "Bearbeiten-Menü", defaultValue: "Bearbeiten",
                                                comment: "Titel des Bearbeiten-Menüs in der Menüleiste"))
        editMenu.addItem(withTitle: String(localized: "Widerrufen"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: String(localized: "Wiederholen"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: String(localized: "Ausschneiden"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: String(localized: "Kopieren"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: String(localized: "Einsetzen"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: String(localized: "Alles auswählen"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        // Wirkt aufs vorderste Issue (Einzelfenster oder Issue-Tab); der
        // AppDelegate graut den Eintrag sonst über validateMenuItem aus.
        let copyLink = NSMenuItem(title: String(localized: "Link zum Issue kopieren"),
                                  action: #selector(AppDelegate.copyIssueLink(_:)),
                                  keyEquivalent: "c")
        copyLink.keyEquivalentModifierMask = [.command, .shift]
        copyLink.target = target
        editMenu.addItem(copyLink)
        editItem.submenu = editMenu

        // MARK: Ansicht
        let viewItem = NSMenuItem()
        main.addItem(viewItem)
        let viewMenu = NSMenu(title: String(localized: "Ansicht"))
        let board = NSMenuItem(title: String(localized: "Board"),
                               action: #selector(AppDelegate.showBoardTab(_:)), keyEquivalent: "1")
        board.target = target
        viewMenu.addItem(board)
        let issue = NSMenuItem(title: String(localized: "Issue", comment: "Tab-Titel: Issue-Tab des Hauptfensters"),
                               action: #selector(AppDelegate.showIssueTab(_:)), keyEquivalent: "2")
        issue.target = target
        viewMenu.addItem(issue)
        let review = NSMenuItem(title: String(localized: "Review & Plan"),
                                action: #selector(AppDelegate.showReviewTab(_:)), keyEquivalent: "3")
        review.target = target
        viewMenu.addItem(review)
        viewMenu.addItem(.separator())
        let back = NSMenuItem(title: String(localized: "Zurück"),
                              action: #selector(AppDelegate.goBack(_:)), keyEquivalent: "[")
        back.target = target
        viewMenu.addItem(back)
        let forward = NSMenuItem(title: String(localized: "Vorwärts"),
                                 action: #selector(AppDelegate.goForward(_:)), keyEquivalent: "]")
        forward.target = target
        viewMenu.addItem(forward)
        viewMenu.addItem(.separator())
        let refresh = NSMenuItem(title: String(localized: "Aktualisieren"),
                                 action: #selector(AppDelegate.refreshCurrentTab(_:)), keyEquivalent: "r")
        refresh.target = target
        viewMenu.addItem(refresh)
        viewItem.submenu = viewMenu

        // MARK: Fenster
        let windowItem = NSMenuItem()
        main.addItem(windowItem)
        let windowMenu = NSMenu(title: String(localized: "Fenster"))
        windowMenu.addItem(withTitle: String(localized: "Im Dock ablegen"),
                           action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        let mainWindow = NSMenuItem(title: String(localized: "Hauptfenster"),
                                    action: #selector(AppDelegate.showMainWindow(_:)), keyEquivalent: "0")
        mainWindow.target = target
        windowMenu.addItem(mainWindow)
        windowMenu.addItem(.separator())
        windowItem.submenu = windowMenu
        NSApp.windowsMenu = windowMenu

        // MARK: Hilfe
        let helpItem = NSMenuItem()
        main.addItem(helpItem)
        let helpMenu = NSMenu(title: String(localized: "Hilfe"))
        let reportProblem = NSMenuItem(title: String(localized: "Problem melden …"),
                                       action: #selector(AppDelegate.reportProblem(_:)), keyEquivalent: "")
        reportProblem.target = target
        helpMenu.addItem(reportProblem)
        let suggestFeature = NSMenuItem(title: String(localized: "Funktion vorschlagen …"),
                                        action: #selector(AppDelegate.suggestFeature(_:)), keyEquivalent: "")
        suggestFeature.target = target
        helpMenu.addItem(suggestFeature)
        helpMenu.addItem(.separator())
        let releaseNotes = NSMenuItem(title: String(localized: "Versionshinweise"),
                                      action: #selector(AppDelegate.openReleaseNotes(_:)), keyEquivalent: "")
        releaseNotes.target = target
        helpMenu.addItem(releaseNotes)
        let project = NSMenuItem(title: String(localized: "iJIRA auf GitHub"),
                                 action: #selector(AppDelegate.openProjectPage(_:)), keyEquivalent: "")
        project.target = target
        helpMenu.addItem(project)
        helpItem.submenu = helpMenu
        NSApp.helpMenu = helpMenu

        NSApp.mainMenu = main
    }
}
