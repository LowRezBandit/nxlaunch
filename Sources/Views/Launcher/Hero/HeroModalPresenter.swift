import AppKit

/// Manages the Hero description modal and screenshot lightbox presentation & navigation.
@MainActor
final class HeroModalPresenter {
    let screenshotLightbox = ScreenshotLightboxView()
    let descriptionModal = DescriptionModalView()

    var isModalOpen: Bool {
        !screenshotLightbox.isHidden || !descriptionModal.isHidden
    }

    func install(in host: NSView) {
        host.addSubview(screenshotLightbox)
        host.addSubview(descriptionModal)
        NSLayoutConstraint.activate([
            screenshotLightbox.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            screenshotLightbox.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            screenshotLightbox.topAnchor.constraint(equalTo: host.topAnchor),
            screenshotLightbox.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            descriptionModal.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            descriptionModal.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            descriptionModal.topAnchor.constraint(equalTo: host.topAnchor),
            descriptionModal.bottomAnchor.constraint(equalTo: host.bottomAnchor),
        ])
    }

    func dismissAll() {
        if !screenshotLightbox.isHidden {
            screenshotLightbox.dismiss()
        }
        if !descriptionModal.isHidden {
            descriptionModal.dismiss()
        }
    }

    func openDescriptionModal(
        title: String,
        description: String,
        status: ControllerStatus?
    ) {
        SoundFX.play(.expand)
        Haptics.play(.tick)
        descriptionModal.present(title: title, description: description, status: status)
    }

    func closeDescriptionModal() {
        SoundFX.play(.collapse)
        Haptics.play(.tick)
        descriptionModal.dismiss()
    }

    func openScreenshotLightbox(
        at index: Int,
        screenshots: [NSImage],
        totalCount: Int,
        titleID: String,
        allowNetwork: Bool,
        status: ControllerStatus?
    ) {
        SoundFX.play(.expand)
        Haptics.play(.tick)
        screenshotLightbox.present(
            ScreenshotLightboxView.PresentationRequest(
                images: screenshots,
                totalCount: totalCount,
                index: index,
                titleID: titleID,
                allowNetwork: allowNetwork,
                status: status
            )
        )
    }

    func closeScreenshotLightbox() {
        SoundFX.play(.collapse)
        Haptics.play(.tick)
        screenshotLightbox.dismiss()
    }

    func handleModalNavigation(_ dir: NavDirection) -> Bool {
        if !screenshotLightbox.isHidden {
            if dir == .left {
                screenshotLightbox.step(-1)
            } else if dir == .right {
                screenshotLightbox.step(1)
            }
            return true
        }
        if !descriptionModal.isHidden {
            if dir == .up {
                descriptionModal.scrollBy(-64)
            } else if dir == .down {
                descriptionModal.scrollBy(64)
            }
            return true
        }
        return false
    }
}
