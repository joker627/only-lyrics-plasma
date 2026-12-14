# Maintainer: joker627 <joker627@users.noreply.github.com>
pkgname=plasma6-applets-only-lyrics-git
pkgver=1.1.0
pkgrel=1
pkgdesc="Minimalist, lightweight real-time synced lyrics widget for KDE Plasma 6"
arch=("any")
url="https://github.com/joker627/only-lyrics-plasma"
license=("GPL-3.0-or-later")
depends=("plasma-workspace" "kirigami")
makedepends=("git" "kpackage")
source=("git+https://github.com/joker627/only-lyrics-plasma.git")
sha256sums=("SKIP")

package() {
    cd "$srcdir/only-lyrics-plasma"
    install -d "$pkgdir/usr/share/plasma/plasmoids/org.manueldev.onlylyrics"
    cp -r contents metadata.json "$pkgdir/usr/share/plasma/plasmoids/org.manueldev.onlylyrics/"
}
