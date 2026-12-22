#!/usr/bin/env bash
set -euo pipefail
umask 022

usage() {
  cat <<'EOF'
Flutter の Linux リリースバンドルから Debian パッケージ (.deb) を作ります。

使い方:
  linux/packaging/build-deb.sh [options]

オプション:
  --channel <release|nightly|debug>  ビルドチャンネル (既定: $SARDRY_CHANNEL または release)
  --version <version>                バージョン名 (既定: $MV_BUILD_VERSION_NAME、必須)
  --bundle <dir>                     Flutter のバンドルディレクトリ
                                     (既定: build/linux/<x64|arm64>/release/bundle)
  --arch <arch>                      Debian のアーキテクチャ
                                     (既定: dpkg --print-architecture)
  --output <dir>                     出力先ディレクトリ (既定: リポジトリルート)
  -h, --help                         このヘルプを表示

環境変数:
  SARDRY_CHANNEL, MV_BUILD_VERSION_NAME, SARDRY_BUNDLE_DIR, DEB_ARCH,
  SARDRY_OUTPUT_DIR
EOF
}

die() {
  echo "error: $*" >&2
  exit 1
}

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "$script_dir/../.." && pwd)"
template_dir="$script_dir/debian"

channel="${SARDRY_CHANNEL:-release}"
version="${MV_BUILD_VERSION_NAME:-}"
bundle_dir="${SARDRY_BUNDLE_DIR:-}"
deb_arch="${DEB_ARCH:-}"
output_dir="${SARDRY_OUTPUT_DIR:-$repo_root}"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --channel)
      [ "$#" -ge 2 ] || die "--channel には値が必要です"
      channel="$2"
      shift 2
      ;;
    --channel=*)
      channel="${1#*=}"
      shift
      ;;
    --version)
      [ "$#" -ge 2 ] || die "--version には値が必要です"
      version="$2"
      shift 2
      ;;
    --version=*)
      version="${1#*=}"
      shift
      ;;
    --bundle)
      [ "$#" -ge 2 ] || die "--bundle には値が必要です"
      bundle_dir="$2"
      shift 2
      ;;
    --bundle=*)
      bundle_dir="${1#*=}"
      shift
      ;;
    --arch)
      [ "$#" -ge 2 ] || die "--arch には値が必要です"
      deb_arch="$2"
      shift 2
      ;;
    --arch=*)
      deb_arch="${1#*=}"
      shift
      ;;
    --output)
      [ "$#" -ge 2 ] || die "--output には値が必要です"
      output_dir="$2"
      shift 2
      ;;
    --output=*)
      output_dir="${1#*=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      die "不明な引数: $1"
      ;;
  esac
done

[ -n "$version" ] || die "バージョンが指定されていません (--version または MV_BUILD_VERSION_NAME)"

if [ -z "$deb_arch" ]; then
  deb_arch="$(dpkg --print-architecture)"
fi

case "$deb_arch" in
  amd64) flutter_arch="x64" ;;
  arm64) flutter_arch="arm64" ;;
  *) die "対応していないアーキテクチャです: $deb_arch (amd64 または arm64)" ;;
esac

case "$channel" in
  release)
    package="sardry"
    display_name="Sardry"
    app_id="com.tomadoi.app.sardry"
    command="sardry"
    ;;
  nightly)
    package="sardry-nightly"
    display_name="Sardry Nightly"
    app_id="com.tomadoi.app.sardry.nightly"
    command="sardry-nightly"
    ;;
  debug)
    package="sardry-debug"
    display_name="Sardry Debug"
    app_id="com.tomadoi.app.sardry.debug"
    command="sardry-debug"
    ;;
  *)
    die "不明なチャンネルです: $channel (release / nightly / debug)"
    ;;
esac

if [ -z "$bundle_dir" ]; then
  bundle_dir="$repo_root/build/linux/$flutter_arch/release/bundle"
fi
[ -d "$bundle_dir" ] || die "バンドルディレクトリが見つかりません: $bundle_dir"
[ -x "$bundle_dir/sardry" ] || die "バンドルの実行ファイルが見つかりません: $bundle_dir/sardry"
[ -d "$bundle_dir/lib" ] || die "バンドルの lib ディレクトリが見つかりません: $bundle_dir/lib"

for template in control.in copyright sardry.desktop.in; do
  [ -f "$template_dir/$template" ] || die "テンプレートが見つかりません: $template_dir/$template"
done

icon_path="$repo_root/assets/icons/app_icon.png"
[ -f "$icon_path" ] || die "アイコンが見つかりません: $icon_path"

maintainer="4ster1sk <146138447+4ster1sk@users.noreply.github.com>"
debian_version="${version}-1"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/sardry-deb.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

pkgroot="$tmp/pkgroot"
install_dir="$pkgroot/usr/lib/$package"
doc_dir="$pkgroot/usr/share/doc/$package"

mkdir -p \
  "$pkgroot/DEBIAN" \
  "$install_dir" \
  "$pkgroot/usr/bin" \
  "$pkgroot/usr/share/applications" \
  "$pkgroot/usr/share/icons/hicolor/256x256/apps" \
  "$doc_dir"

# Flutter のバンドル一式を /usr/lib/<package>/ に配置する。
# 実行ファイルの RPATH ($ORIGIN/lib) と Flutter の data/ 探索は
# /proc/self/exe の位置を基準にするため、この配置のまま動く。
cp -a "$bundle_dir"/. "$install_dir"/
chmod -R u+rwX,go+rX,go-w "$install_dir"
chmod 0755 "$install_dir/sardry"

ln -s "../lib/$package/sardry" "$pkgroot/usr/bin/$command"

install -m 0644 "$icon_path" \
  "$pkgroot/usr/share/icons/hicolor/256x256/apps/${app_id}.png"

sed \
  -e "s#@DISPLAY_NAME@#${display_name}#g" \
  -e "s#@COMMAND@#${command}#g" \
  -e "s#@APP_ID@#${app_id}#g" \
  "$template_dir/sardry.desktop.in" \
  > "$pkgroot/usr/share/applications/${app_id}.desktop"
chmod 0644 "$pkgroot/usr/share/applications/${app_id}.desktop"

install -m 0644 "$template_dir/copyright" "$doc_dir/copyright"
install -m 0644 "$repo_root/NOTICE" "$doc_dir/NOTICE"
install -m 0644 "$repo_root/LICENSES/Apache-2.0.txt" "$doc_dir/Apache-2.0.txt"

changelog_date="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"
cat > "$tmp/changelog" <<EOF
${package} (${debian_version}) unstable; urgency=medium

  * Packaged ${display_name} (${channel} channel) for Linux.

 -- ${maintainer}  ${changelog_date}
EOF
install -m 0644 "$tmp/changelog" "$doc_dir/changelog.Debian"
gzip -9n "$doc_dir/changelog.Debian"

installed_size="$(du -sk "$pkgroot/usr" | cut -f1)"

# dpkg-shlibdeps は debian/control と debian/changelog のある作業ディレクトリで
# 実行する。-l にはパッケージ内パスを渡し、バンドル内のライブラリを $pkgroot 内で
# 解決させることでシステム側の同名ライブラリへのフォールバックと外部依存化を防ぐ。
shlib_work="$tmp/shlibdeps"
mkdir -p "$shlib_work/debian"
cat > "$shlib_work/debian/control" <<EOF
Source: ${package}
Section: net
Priority: optional
Maintainer: ${maintainer}

Package: ${package}
Architecture: ${deb_arch}
Description: Matrix client with chat and voice channels
EOF
cp "$tmp/changelog" "$shlib_work/debian/changelog"

mapfile -t shlib_files < <(
  find "$install_dir/lib" -type f \( -name '*.so' -o -name '*.so.*' \) \
    ! -name 'libapp.so' | LC_ALL=C sort
)

shlibs_output="$(
  cd "$shlib_work"
  dpkg-shlibdeps -O -l"/usr/lib/$package/lib" "$install_dir/sardry" "${shlib_files[@]}"
)"
case "$shlibs_output" in
  shlibs:Depends=*)
    shlibs_depends="${shlibs_output#shlibs:Depends=}"
    ;;
  *)
    die "dpkg-shlibdeps の出力を解釈できませんでした: $shlibs_output"
    ;;
esac
[ -n "$shlibs_depends" ] || die "dpkg-shlibdeps が依存パッケージを計算できませんでした"

sed \
  -e "s#@PACKAGE@#${package}#g" \
  -e "s#@VERSION@#${debian_version}#g" \
  -e "s#@ARCH@#${deb_arch}#g" \
  -e "s#@INSTALLED_SIZE@#${installed_size}#g" \
  -e "s#@DEPENDS@#${shlibs_depends}#g" \
  -e "s#@DISPLAY_NAME@#${display_name}#g" \
  -e "s#@CHANNEL@#${channel}#g" \
  "$template_dir/control.in" \
  > "$pkgroot/DEBIAN/control"
chmod 0644 "$pkgroot/DEBIAN/control"

(
  cd "$pkgroot"
  find usr -type f -print0 | LC_ALL=C sort -z | xargs -0 -r md5sum > DEBIAN/md5sums
)
chmod 0644 "$pkgroot/DEBIAN/md5sums"

mkdir -p "$output_dir"
outfile="$output_dir/${package}_${debian_version}_${deb_arch}.deb"
dpkg-deb --root-owner-group --build "$pkgroot" "$outfile" >/dev/null
printf '%s\n' "$outfile"
