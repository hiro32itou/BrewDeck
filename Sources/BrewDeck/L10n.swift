import Foundation

/// 表示言語。既定は英語。
enum Language: String, CaseIterable, Identifiable {
    case en
    case ja
    case zh = "zh-Hans"
    case es

    static let key = "language"

    var id: String { rawValue }
    var locale: Locale { Locale(identifier: rawValue) }

    /// 言語の選択肢は、その言語自身の表記で見せる。
    var displayName: String {
        switch self {
        case .en: return "English"
        case .ja: return "日本語"
        case .zh: return "简体中文"
        case .es: return "Español"
        }
    }

    /// 翻訳表の列番号。英語は表のキーそのものなので列を持たない。
    fileprivate var column: Int? {
        switch self {
        case .en: return nil
        case .ja: return 0
        case .zh: return 1
        case .es: return 2
        }
    }

    /// 起動した時点の言語。macOSが用意するメニューは、この言語のまま変わらない。
    static let atLaunch = current

    static var current: Language {
        Language(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .en
    }

    /// 言語を保存する。macOSが用意するメニューなども次回の起動から同じ言語になるよう、
    /// このアプリだけの言語設定（AppleLanguages）にも反映する。
    static func apply(_ language: Language) {
        UserDefaults.standard.set(language.rawValue, forKey: key)
        UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
    }
}

/// 英語の文言をキーにして、現在の言語の文言を返す。書式の引数は %ld（整数）と %@（文字列）。
func tr(_ key: String, _ args: CVarArg...) -> String {
    let language = Language.current
    var template = key
    if let column = language.column, let row = L10n.table[key] {
        template = row[column]
    }
    return args.isEmpty ? template : String(format: template, locale: language.locale, arguments: args)
}

enum L10n {
    static func formatDate(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .numeric, time: .omitted).locale(Language.current.locale))
    }

    /// 英語: [日本語, 中国語（簡体字）, スペイン語]
    static let table: [String: [String]] = [
        "Overview": ["概要", "概览", "Resumen"],
        "Packages": ["パッケージ", "软件包", "Paquetes"],
        "Discover": ["探す", "查找", "Explorar"],
        "Updates": ["更新", "更新", "Actualizaciones"],
        "Services": ["サービス", "服务", "Servicios"],
        "Cleanup": ["掃除", "清理", "Limpieza"],
        "Could not read the package list. %@": ["パッケージ一覧を読めませんでした。%@", "无法读取软件包列表。%@", "No se pudo leer la lista de paquetes. %@"],
        "Could not read update information. %@": ["更新情報を読めませんでした。%@", "无法读取更新信息。%@", "No se pudo leer la información de actualizaciones. %@"],
        "Failed with exit code %ld.": ["終了コード %ld で失敗しました。", "失败，退出代码 %ld。", "Falló con el código de salida %ld."],
        "Check for Updates": ["最新情報を取得", "检查更新", "Buscar actualizaciones"],
        "Upgrade %ld packages": ["%ld件をアップグレード", "升级 %ld 个软件包", "Actualizar %ld paquetes"],
        "Upgrade All": ["すべてアップグレード", "全部升级", "Actualizar todo"],
        "Start %@": ["%@ を開始", "启动 %@", "Iniciar %@"],
        "Stop %@": ["%@ を停止", "停止 %@", "Detener %@"],
        "Restart %@": ["%@ を再起動", "重新启动 %@", "Reiniciar %@"],
        "No packages match “%@”.": ["「%@」に一致するパッケージは見つかりませんでした。", "没有与“%@”匹配的软件包。", "Ningún paquete coincide con «%@»."],
        "Showing %ld of %ld results. Add more words to narrow the search.": ["%2$ld件中%1$ld件を表示しています。語を足すと絞り込めます。", "显示 %2$ld 个结果中的 %1$ld 个。添加更多关键词可缩小范围。", "Mostrando %ld de %ld resultados. Añade más palabras para acotar la búsqueda."],
        "Results found: %ld.": ["%ld件見つかりました。", "找到 %ld 个结果。", "Resultados encontrados: %ld."],
        "Install %@": ["%@ をインストール", "安装 %@", "Instalar %@"],
        "Uninstall %@": ["%@ をアンインストール", "卸载 %@", "Desinstalar %@"],
        "Remove Unused Dependencies": ["不要になった依存を削除", "移除不再需要的依赖", "Eliminar dependencias sin uso"],
        "Run Cleanup": ["掃除を実行", "执行清理", "Ejecutar limpieza"],
        "Could not write to ~/.zprofile: %@": ["~/.zprofile に書き込めませんでした: %@", "无法写入 ~/.zprofile：%@", "No se pudo escribir en ~/.zprofile: %@"],
        "Formula": ["フォーミュラ", "Formula", "Fórmula"],
        "Dependency": ["依存", "依赖", "Dependencia"],
        "All": ["すべて", "全部", "Todos"],
        "Installed by You": ["自分で入れた", "手动安装", "Instalados por ti"],
        "Running": ["稼働中", "运行中", "En ejecución"],
        "Scheduled": ["スケジュール済み", "已计划", "Programado"],
        "Stopped": ["停止中", "已停止", "Detenido"],
        "Error": ["エラー", "错误", "Error"],
        "Outdated": ["更新待ち", "待更新", "Desactualizados"],
        "Your Formulae": ["自分で入れたフォーミュラ", "手动安装的 Formula", "Tus fórmulas"],
        "Dependency Formulae": ["依存で入ったフォーミュラ", "依赖 Formula", "Fórmulas dependientes"],
        "Casks (Apps)": ["Cask（アプリ）", "Cask（应用）", "Casks (apps)"],
        "Running Services": ["稼働中のサービス", "运行中的服务", "Servicios activos"],
        "Cache": ["キャッシュ", "缓存", "Caché"],
        "Needs Attention": ["気にしておくこと", "需要关注", "Requiere atención"],
        "Nothing needs your attention.": ["対応が必要なものはありません。", "没有需要处理的事项。", "No hay nada pendiente."],
        "Packages with a newer version: %ld.": ["%ld件のパッケージに新しいバージョンがあります。", "%ld 个软件包有新版本。", "Paquetes con una versión más reciente: %ld."],
        "View Updates": ["更新を見る", "查看更新", "Ver actualizaciones"],
        "Service %@ is in an abnormal state (%@).": ["サービス %@ が異常な状態です（%@）。", "服务 %@ 状态异常（%@）。", "El servicio %@ está en un estado anómalo (%@)."],
        "View Services": ["サービスを見る", "查看服务", "Ver servicios"],
        "Cleanup can free about %@.": ["掃除で約 %@ 空けられます。", "清理可释放约 %@。", "La limpieza puede liberar unos %@."],
        "View Cleanup": ["掃除を見る", "查看清理", "Ver limpieza"],
        "Dependencies no longer used by anything: %ld.": ["どこからも使われなくなった依存が%ld件あります。", "有 %ld 个依赖已不再被使用。", "Dependencias que ya nadie usa: %ld."],
        "The shell setup for using the brew command in Terminal was not found.": ["ターミナルで brew コマンドを使うための設定が見つかりません。", "未找到在终端中使用 brew 命令所需的配置。", "No se encontró la configuración para usar el comando brew en Terminal."],
        "Add Setup…": ["設定を追加…", "添加配置…", "Añadir configuración…"],
        "Add the setup to ~/.zprofile?": ["~/.zprofile に設定を追加しますか？", "要将配置添加到 ~/.zprofile 吗？", "¿Añadir la configuración a ~/.zprofile?"],
        "Add": ["追加する", "添加", "Añadir"],
        "Cancel": ["キャンセル", "取消", "Cancelar"],
        "The following line will be appended to ~/.zprofile.": ["次の1行を ~/.zprofile の末尾に追記します。", "将在 ~/.zprofile 末尾追加以下一行。", "Se añadirá la siguiente línea al final de ~/.zprofile."],
        "Filter": ["絞り込み", "筛选", "Filtro"],
        "%ld items": ["%ld件", "%ld 项", "%ld elementos"],
        "Name": ["名前", "名称", "Nombre"],
        "Type": ["種類", "类型", "Tipo"],
        "Version": ["バージョン", "版本", "Versión"],
        "Description": ["説明", "描述", "Descripción"],
        "Install Date": ["インストール日", "安装日期", "Instalación"],
        "A newer version is available": ["新しいバージョンがあります", "有新版本", "Hay una versión más reciente"],
        "Version is pinned": ["バージョンを固定しています", "版本已固定", "Versión fijada"],
        "Search by name or description": ["名前や説明で検索", "按名称或描述搜索", "Buscar por nombre o descripción"],
        "Homepage": ["ホームページ", "主页", "Página web"],
        "Uninstall…": ["アンインストール…", "卸载…", "Desinstalar…"],
        "Remove this package": ["このパッケージを削除します", "移除此软件包", "Eliminar este paquete"],
        "Cannot be removed because other packages depend on it": ["他のパッケージが必要としているため、削除できません", "其他软件包依赖它，无法移除", "No se puede eliminar porque otros paquetes dependen de él"],
        "Depends on": ["必要としているもの", "依赖于", "Depende de"],
        "None": ["なし", "无", "Ninguno"],
        "Required by": ["これを必要としているもの", "被以下依赖", "Requerido por"],
        "None (not used by any other package)": ["なし（他のパッケージからは使われていません）", "无（未被其他软件包使用）", "Ninguno (ningún otro paquete lo usa)"],
        "Uninstall %@?": ["%@ をアンインストールしますか？", "要卸载 %@ 吗？", "¿Desinstalar %@?"],
        "Uninstall": ["アンインストール", "卸载", "Desinstalar"],
        "The app itself will be removed. Its settings and data will remain.": ["アプリ本体を削除します。アプリの設定やデータは残ります。", "将移除应用本身，其设置和数据会保留。", "Se eliminará la app. Sus ajustes y datos se conservarán."],
        "Only this package will be removed. Dependencies installed for it will remain and can be removed together from the Cleanup screen.": ["このパッケージだけを削除します。これのために入っていた依存は残り、「掃除」画面からまとめて削除できます。", "仅移除此软件包。为它安装的依赖会保留，可在“清理”页面统一移除。", "Solo se eliminará este paquete. Las dependencias instaladas para él se conservarán y podrán eliminarse juntas desde la pantalla Limpieza."],
        "Services with problems: %@": ["異常なサービス: %@", "异常的服务：%@", "Servicios con problemas: %@"],
        ", ": ["、", "、", ", "],
        "Everything is up to date": ["すべて最新です", "全部为最新", "Todo está al día"],
        "Use Check for Updates in the toolbar to look for new versions again.": ["ツールバーの「最新情報を取得」で、新しいバージョンが出ていないか調べ直せます。", "可使用工具栏中的“检查更新”重新查找新版本。", "Usa «Buscar actualizaciones» en la barra de herramientas para volver a buscar versiones nuevas."],
        "Select All": ["すべて選択", "全选", "Seleccionar todo"],
        "Deselect All": ["選択を解除", "取消全选", "Deseleccionar todo"],
        "%ld of %ld selected": ["%2$ld件中%1$ld件を選択", "已选择 %2$ld 项中的 %1$ld 项", "%ld de %ld seleccionados"],
        "Upgrade Selected (%ld)": ["選択した%ld件をアップグレード", "升级所选（%ld）", "Actualizar selección (%ld)"],
        "Pinned": ["固定中", "已固定", "Fijado"],
        "Upgrade all %ld packages?": ["%ld件すべてをアップグレードしますか？", "要升级全部 %ld 个软件包吗？", "¿Actualizar los %ld paquetes?"],
        "Other packages that depend on them may be upgraded as well. Pinned packages are skipped.": ["依存関係にある他のパッケージも一緒に更新されることがあります。固定中のものは対象外です。", "与之存在依赖关系的其他软件包也可能一并升级。已固定的软件包会被跳过。", "También pueden actualizarse otros paquetes relacionados por dependencias. Los paquetes fijados se omiten."],
        "Upgrade the %ld selected packages?": ["選択した%ld件をアップグレードしますか？", "要升级所选的 %ld 个软件包吗？", "¿Actualizar los %ld paquetes seleccionados?"],
        "Upgrade": ["アップグレード", "升级", "Actualizar"],
        "No Services": ["サービスはありません", "没有服务", "No hay servicios"],
        "Packages that run in the background, such as databases, appear here once installed.": ["データベースなど、常駐するパッケージを入れるとここに表示されます。", "安装数据库等后台运行的软件包后，会显示在这里。", "Los paquetes que se ejecutan en segundo plano, como las bases de datos, aparecerán aquí al instalarlos."],
        "User: %@": ["ユーザー: %@", "用户：%@", "Usuario: %@"],
        "Restart": ["再起動", "重新启动", "Reiniciar"],
        "Stop": ["停止", "停止", "Detener"],
        "Start": ["開始", "启动", "Iniciar"],
        "Nothing to Clean Up": ["掃除するものはありません", "没有可清理的内容", "No hay nada que limpiar"],
        "The cache is currently %@.": ["キャッシュの現在の大きさは %@ です。", "缓存当前大小为 %@。", "La caché ocupa actualmente %@."],
        "Unused Dependencies (%ld)": ["使われなくなった依存 %ld件", "不再使用的依赖（%ld）", "Dependencias sin uso (%ld)"],
        "Formulae that were installed for other packages and are no longer needed by anything.": ["他のパッケージのために入り、今はどこからも必要とされていないフォーミュラです。", "为其他软件包安装、现已不再被需要的 Formula。", "Fórmulas que se instalaron para otros paquetes y que ya nadie necesita."],
        "Remove Dependencies…": ["依存を削除…", "移除依赖…", "Eliminar dependencias…"],
        "Old Versions and Cache (%ld)": ["古いバージョンとキャッシュ %ld件", "旧版本和缓存（%ld）", "Versiones antiguas y caché (%ld)"],
        "Old Versions and Cache — about %@": ["古いバージョンとキャッシュ　約 %@", "旧版本和缓存，约 %@", "Versiones antiguas y caché: unos %@"],
        "Currently installed versions are not removed.": ["インストール済みの現行バージョンは消えません。", "当前已安装的版本不会被移除。", "Las versiones instaladas actualmente no se eliminan."],
        "Run Cleanup…": ["掃除を実行…", "执行清理…", "Ejecutar limpieza…"],
        "Run cleanup?": ["掃除を実行しますか？", "要执行清理吗？", "¿Ejecutar la limpieza?"],
        "Delete": ["削除する", "删除", "Eliminar"],
        "%ld old versions and cache items will be deleted. This cannot be undone.": ["古いバージョンとキャッシュ%ld件を削除します。この操作は取り消せません。", "将删除 %ld 项旧版本和缓存。此操作无法撤销。", "Se eliminarán %ld elementos de versiones antiguas y caché. Esta acción no se puede deshacer."],
        "Remove unused dependencies?": ["使われなくなった依存を削除しますか？", "要移除不再使用的依赖吗？", "¿Eliminar las dependencias sin uso?"],
        "Search by package name (e.g. ripgrep)": ["パッケージ名で検索（例: ripgrep）", "按软件包名称搜索（例如 ripgrep）", "Buscar por nombre de paquete (p. ej., ripgrep)"],
        "Search": ["検索", "搜索", "Buscar"],
        "Searching…": ["検索中…", "正在搜索…", "Buscando…"],
        "Find Packages": ["パッケージを探す", "查找软件包", "Buscar paquetes"],
        "Enter part of a name and search to see the formulae and casks you can install.": ["名前の一部を入力して検索すると、インストールできるフォーミュラとCaskが表示されます。", "输入名称的一部分并搜索，即可显示可安装的 Formula 和 Cask。", "Escribe parte de un nombre y busca para ver las fórmulas y casks que puedes instalar."],
        "Installed": ["インストール済み", "已安装", "Instalado"],
        "Install…": ["インストール…", "安装…", "Instalar…"],
        "Install %@?": ["%@ をインストールしますか？", "要安装 %@ 吗？", "¿Instalar %@?"],
        "Install": ["インストール", "安装", "Instalar"],
        "The app will be installed. For casks that need administrator privileges, a password prompt appears during installation.": ["アプリをインストールします。管理者権限が必要なCaskでは、途中でパスワードの入力画面が出ます。", "将安装该应用。对于需要管理员权限的 Cask，安装过程中会出现密码输入窗口。", "Se instalará la app. Para los casks que requieren privilegios de administrador, aparecerá una solicitud de contraseña durante la instalación."],
        "Required dependencies will be installed as well.": ["必要な依存パッケージも一緒にインストールされます。", "所需的依赖也会一并安装。", "También se instalarán las dependencias necesarias."],
        "Runs brew update and checks for updates again": ["brew update を実行して、更新の有無を調べ直します", "运行 brew update 并重新检查更新", "Ejecuta brew update y vuelve a buscar actualizaciones"],
        "Settings": ["設定", "设置", "Ajustes"],
        "Open Settings": ["設定を開きます", "打开设置", "Abrir Ajustes"],
        "Loading Homebrew status…": ["Homebrewの状態を読み込んでいます…", "正在读取 Homebrew 状态…", "Cargando el estado de Homebrew…"],
        "Running…": ["実行中…", "正在执行…", "En ejecución…"],
        "Failed. Check the log.": ["失敗しました。ログを確認してください。", "失败，请查看日志。", "Falló. Revisa el registro."],
        "Done": ["完了しました", "已完成", "Completado"],
        "Close": ["閉じる", "关闭", "Cerrar"],
        "Taps": ["タップ", "Tap 软件源", "Taps"],
        "Backup and Diagnosis": ["バックアップと診断", "备份与诊断", "Copia y diagnóstico"],
        "Uninstall %@ and remove its data": ["%@ をデータごとアンインストール", "卸载 %@ 并移除其数据", "Desinstalar %@ y eliminar sus datos"],
        "Pin %@": ["%@ を固定", "固定 %@", "Fijar %@"],
        "Unpin %@": ["%@ の固定を解除", "取消固定 %@", "Dejar de fijar %@"],
        "Add tap %@": ["タップ %@ を追加", "添加 Tap %@", "Añadir el tap %@"],
        "Remove tap %@": ["タップ %@ を削除", "移除 Tap %@", "Eliminar el tap %@"],
        "Export Brewfile": ["Brewfileを書き出す", "导出 Brewfile", "Exportar Brewfile"],
        "Install from Brewfile": ["Brewfileからインストール", "从 Brewfile 安装", "Instalar desde Brewfile"],
        "Unpin": ["固定を解除", "取消固定", "Dejar de fijar"],
        "Pin Version": ["バージョンを固定", "固定版本", "Fijar versión"],
        "A pinned package is skipped when upgrading": ["固定したパッケージは、アップグレードの対象から外れます", "已固定的软件包在升级时会被跳过", "Un paquete fijado se omite al actualizar"],
        "Uninstall and Remove Data": ["データごとアンインストール", "卸载并移除数据", "Desinstalar y eliminar datos"],
        "“Uninstall” removes the app and keeps its settings and data. “Uninstall and Remove Data” also deletes the settings and data files the cask lists, which cannot be undone.": ["「アンインストール」はアプリ本体を取り除き、設定やデータは残します。「データごとアンインストール」は、Caskに記載された設定やデータのファイルも削除し、元に戻せません。", "“卸载”会移除应用并保留其设置和数据。“卸载并移除数据”还会删除该 Cask 列出的设置和数据文件，且无法撤销。", "«Desinstalar» elimina la app y conserva sus ajustes y datos. «Desinstalar y eliminar datos» borra también los archivos de ajustes y datos que indica el cask, y no se puede deshacer."],
        "user/repository": ["利用者名/リポジトリ名", "用户名/仓库名", "usuario/repositorio"],
        "Repository URL (optional)": ["リポジトリのURL（省略可）", "仓库 URL（可选）", "URL del repositorio (opcional)"],
        "Add Tap": ["タップを追加", "添加 Tap", "Añadir tap"],
        "A tap is an extra source of packages. Adding one downloads and trusts package definitions from that repository, so add only taps you trust.": ["タップは、追加のパッケージ置き場です。追加すると、そのリポジトリにあるパッケージの定義を取り込んで信頼することになるので、信頼できるものだけを追加してください。", "Tap 是额外的软件包来源。添加后会下载并信任该仓库中的软件包定义，因此请只添加你信任的 Tap。", "Un tap es una fuente adicional de paquetes. Al añadirlo se descargan las definiciones de paquetes de ese repositorio y se confía en ellas, así que añade solo taps de confianza."],
        "No Taps": ["タップはありません", "没有 Tap", "No hay taps"],
        "Only the standard Homebrew packages are in use.": ["Homebrew標準のパッケージだけを使っています。", "当前只使用 Homebrew 的标准软件包。", "Solo se usan los paquetes estándar de Homebrew."],
        "Formulae: %ld, Casks: %ld": ["フォーミュラ: %ld、Cask: %ld", "Formula：%ld，Cask：%ld", "Fórmulas: %ld, Casks: %ld"],
        "Remove…": ["削除…", "移除…", "Eliminar…"],
        "Remove tap %@?": ["タップ %@ を削除しますか？", "要移除 Tap %@ 吗？", "¿Eliminar el tap %@?"],
        "Remove": ["削除", "移除", "Eliminar"],
        "Packages from this tap can no longer be installed or upgraded. A tap that still has installed packages cannot be removed.": ["このタップのパッケージは、インストールもアップグレードもできなくなります。インストール済みのパッケージが残っているタップは削除できません。", "将无法再安装或升级来自此 Tap 的软件包。仍有已安装软件包的 Tap 无法移除。", "Los paquetes de este tap ya no se podrán instalar ni actualizar. No se puede eliminar un tap que aún tiene paquetes instalados."],
        "Brewfile": ["Brewfile", "Brewfile", "Brewfile"],
        "A Brewfile is a list of everything installed through Homebrew. Export it to carry your setup to another Mac, and install from it there to get the same packages.": ["Brewfileは、Homebrewで入れたものの一覧です。書き出して別のMacに持っていき、そこで読み込むと、同じパッケージをまとめて入れられます。", "Brewfile 是通过 Homebrew 安装的所有内容的清单。导出后可带到另一台 Mac，在那里从它安装即可获得相同的软件包。", "Un Brewfile es una lista de todo lo instalado con Homebrew. Expórtalo para llevar tu configuración a otro Mac e instala desde él allí para obtener los mismos paquetes."],
        "Export…": ["書き出す…", "导出…", "Exportar…"],
        "Install from File…": ["ファイルからインストール…", "从文件安装…", "Instalar desde archivo…"],
        "Installing adds what is missing and does not upgrade what is already installed. The list can also include items managed by other tools, such as global npm packages.": ["インストールでは、足りないものだけを入れ、すでに入っているものは更新しません。一覧には、npmのグローバルパッケージなど、他のツールが管理するものが含まれることがあります。", "安装时只补充缺少的项目，不会升级已安装的项目。清单中还可能包含由其他工具管理的项目，例如全局 npm 软件包。", "La instalación añade lo que falta y no actualiza lo ya instalado. La lista también puede incluir elementos gestionados por otras herramientas, como paquetes globales de npm."],
        "Diagnosis": ["診断", "诊断", "Diagnóstico"],
        "Checks the Homebrew installation for common problems (brew doctor). Nothing is changed.": ["Homebrewの環境に、よくある問題がないかを調べます（brew doctor）。何も変更しません。", "检查 Homebrew 安装是否存在常见问题（brew doctor）。不会做任何更改。", "Comprueba si la instalación de Homebrew tiene problemas habituales (brew doctor). No se modifica nada."],
        "Run Diagnosis": ["診断を実行", "运行诊断", "Ejecutar diagnóstico"],
        "No problems found": ["問題は見つかりませんでした", "未发现问题", "No se han encontrado problemas"],
        "Homebrew reported items to review": ["確認したほうがよい点があります", "Homebrew 报告了需要查看的事项", "Homebrew ha indicado puntos que revisar"],
        "These messages come from Homebrew and are shown in English. Warnings are advice, and Homebrew often keeps working without acting on them.": ["この文面はHomebrewが出力したもので、英語のまま表示しています。警告は助言であり、対処しなくてもHomebrewは動くことが多いです。", "这些信息来自 Homebrew，以英文显示。警告属于建议，即使不处理，Homebrew 通常也能继续工作。", "Estos mensajes proceden de Homebrew y se muestran en inglés. Las advertencias son consejos y Homebrew suele seguir funcionando aunque no se atiendan."],
        "Install from this Brewfile?": ["このBrewfileからインストールしますか？", "要从此 Brewfile 安装吗？", "¿Instalar desde este Brewfile?"],
        "%@\n\nEverything listed in the file that is not yet installed will be installed. A Brewfile is a program that Homebrew runs, so use only a file you created or trust.": ["%@\n\nファイルに書かれたもののうち、まだ入っていないものをすべてインストールします。BrewfileはHomebrewが実行するプログラムなので、自分で作ったものか、信頼できるものだけを使ってください。", "%@\n\n文件中列出但尚未安装的所有项目都将被安装。Brewfile 是由 Homebrew 运行的程序，因此请只使用你自己创建或信任的文件。", "%@\n\nSe instalará todo lo que figure en el archivo y aún no esté instalado. Un Brewfile es un programa que Homebrew ejecuta, así que usa solo un archivo creado por ti o de confianza."],
        "Stopped because the installer's signature could not be verified.": ["インストーラーの署名を確認できなかったため、中止しました。", "无法验证安装程序的签名，已中止。", "Se detuvo porque no se pudo verificar la firma del instalador."],
        "Could not open the installer. Open %@ manually.": ["インストーラーを開けませんでした。%@ を手動で開いてください。", "无法打开安装程序。请手动打开 %@。", "No se pudo abrir el instalador. Abre %@ manualmente."],
        "Download failed: %@": ["ダウンロードに失敗しました: %@", "下载失败：%@", "La descarga falló: %@"],
        "Homebrew Is Not Installed Yet": ["Homebrewがまだ入っていません", "尚未安装 Homebrew", "Homebrew aún no está instalado"],
        "The official installer will be downloaded and opened. macOS will ask for your administrator password along the way.\nThis screen switches automatically once installation finishes.": ["公式のインストーラーを取得して開きます。途中でmacOSが管理者パスワードを尋ねます。\nインストールが終わると、この画面は自動で切り替わります。", "将下载并打开官方安装程序。过程中 macOS 会要求输入管理员密码。\n安装完成后，此页面会自动切换。", "Se descargará y abrirá el instalador oficial. macOS te pedirá la contraseña de administrador durante el proceso.\nEsta pantalla cambiará automáticamente cuando termine la instalación."],
        "Source: %@ (about 160 MB)\nInstall location: /opt/homebrew (Apple Silicon only)": ["取得元: %@（約160MB）\nインストール先: /opt/homebrew（Apple Silicon専用）", "来源：%@（约 160 MB）\n安装位置：/opt/homebrew（仅限 Apple 芯片）", "Origen: %@ (unos 160 MB)\nUbicación: /opt/homebrew (solo Apple Silicon)"],
        "Install Homebrew": ["Homebrewをインストール", "安装 Homebrew", "Instalar Homebrew"],
        "Preparing…": ["準備中…", "正在准备…", "Preparando…"],
        "Open the Installer Again": ["インストーラーをもう一度開く", "再次打开安装程序", "Abrir el instalador de nuevo"],
        "Try Again": ["やり直す", "重试", "Reintentar"],
        "Downloading the installer… %ld%%": ["インストーラーをダウンロード中… %ld%%", "正在下载安装程序… %ld%%", "Descargando el instalador… %ld%%"],
        "Verifying the signature…": ["署名を確認しています…", "正在验证签名…", "Verificando la firma…"],
        "The installer is open. Follow the on-screen instructions.": ["インストーラーを開きました。画面の案内に沿って進めてください。", "已打开安装程序，请按屏幕提示操作。", "El instalador está abierto. Sigue las instrucciones en pantalla."],
        "Signed by: %@": ["署名: %@", "签名：%@", "Firmado por: %@"],
        "Language": ["言語", "语言", "Idioma"],
        "BrewDeck’s own screens switch right away. Menus provided by macOS switch after a restart.": ["BrewDeckの画面はすぐに切り替わります。macOSが用意するメニューは、再起動すると切り替わります。", "BrewDeck 自身的界面会立即切换。macOS 提供的菜单在重新启动后切换。", "Las pantallas de BrewDeck cambian al instante. Los menús que proporciona macOS cambian tras reiniciar."],
        "Restart Now": ["今すぐ再起動", "立即重新启动", "Reiniciar ahora"],
        "Quits BrewDeck and opens it again": ["BrewDeckを終了して、開き直します", "退出 BrewDeck 并重新打开", "Cierra BrewDeck y lo vuelve a abrir"],
        "Administrator Password": ["管理者パスワード", "管理员密码", "Contraseña de administrador"],
        "Remember the password while the app is running": ["アプリの起動中だけパスワードを記憶する", "仅在应用运行期间记住密码", "Recordar la contraseña mientras la app esté abierta"],
        "Once entered, you won't be asked again until you quit BrewDeck. The password is kept only in memory and never saved to a file. While it is remembered, other programs running under your account on this Mac have a higher chance of reading it than if it were not remembered.": ["一度入力すると、BrewDeckを終了するまで再入力が不要になります。パスワードはメモリ上にだけ置き、ファイルには保存しません。記憶している間は、このMacであなたの権限で動く他のプログラムから読み取られる可能性が、記憶しない場合より高くなります。", "输入一次后，在退出 BrewDeck 之前无需再次输入。密码仅保存在内存中，不会写入文件。在记住密码期间，这台 Mac 上以你的权限运行的其他程序读取到它的可能性，会比不记住时更高。", "Tras introducirla una vez, no se te volverá a pedir hasta que salgas de BrewDeck. La contraseña se guarda solo en memoria y nunca en un archivo. Mientras esté recordada, otros programas que se ejecuten con tu cuenta en este Mac tienen más posibilidades de leerla que si no se recordara."],
        "Forget the Remembered Password Now": ["記憶したパスワードを今すぐ忘れる", "立即忘记已记住的密码", "Olvidar ahora la contraseña recordada"],
        "Startup": ["起動", "启动", "Inicio"],
        "Open automatically at login": ["ログイン時に自動で起動する", "登录时自动打开", "Abrir automáticamente al iniciar sesión"],
        "Keep running after the window is closed": ["ウインドウを閉じても終了しない（常駐する）", "关闭窗口后继续运行", "Seguir abierto al cerrar la ventana"],
        "Show the number of outdated packages in the menu bar": ["メニューバーに更新待ちの件数を表示する", "在菜单栏中显示待更新的数量", "Mostrar el número de paquetes desactualizados en la barra de menús"],
        "The menu bar icon is always shown while BrewDeck is running. With this on, BrewDeck stays in the menu bar after its window is closed, and when opened automatically at login it starts without opening a window.": ["メニューバーのアイコンは、BrewDeckの起動中は常に表示されます。これをオンにすると、ウインドウを閉じてもBrewDeckはメニューバーに残り、ログイン時の自動起動ではウインドウを開かずに起動します。", "BrewDeck 运行期间，菜单栏图标始终显示。开启后，关闭窗口时 BrewDeck 会保留在菜单栏中，登录时自动打开也不会打开窗口。", "El icono de la barra de menús se muestra siempre que BrewDeck esté abierto. Con esta opción activada, BrewDeck permanece en la barra de menús al cerrar la ventana y, si se abre automáticamente al iniciar sesión, arranca sin abrir ninguna ventana."],
        "Could not change the login item: %@": ["ログイン項目を変更できませんでした: %@", "无法更改登录项：%@", "No se pudo cambiar el ítem de inicio de sesión: %@"],
        "Homebrew is not installed": ["Homebrewは未導入です", "未安装 Homebrew", "Homebrew no está instalado"],
        "Loading…": ["読み込み中…", "正在加载…", "Cargando…"],
        "Outdated: %ld": ["更新待ち: %ld件", "待更新：%ld", "Desactualizados: %ld"],
        "Running services: %ld / %ld": ["稼働中のサービス: %ld / %ld", "运行中的服务：%ld / %ld", "Servicios activos: %ld / %ld"],
        "Open BrewDeck": ["BrewDeckを開く", "打开 BrewDeck", "Abrir BrewDeck"],
        "Settings…": ["設定…", "设置…", "Ajustes…"],
        "Quit BrewDeck": ["BrewDeckを終了", "退出 BrewDeck", "Salir de BrewDeck"],
        "Administrator Password Required": ["管理者パスワードが必要です", "需要管理员密码", "Se requiere la contraseña de administrador"],
        "This Homebrew operation needs administrator privileges. Enter the login password for this Mac.": ["Homebrewの操作に管理者権限が必要です。このMacのログインパスワードを入力してください。", "此 Homebrew 操作需要管理员权限。请输入这台 Mac 的登录密码。", "Esta operación de Homebrew requiere privilegios de administrador. Introduce la contraseña de inicio de sesión de este Mac."],
        "The password you enter is kept in memory until you quit BrewDeck.": ["入力したパスワードは、BrewDeckを終了するまでメモリ上に記憶します。", "输入的密码会保存在内存中，直到退出 BrewDeck。", "La contraseña que introduzcas se guardará en memoria hasta que salgas de BrewDeck."],
        "The password you enter is not remembered.": ["入力したパスワードは記憶しません。", "不会记住输入的密码。", "La contraseña que introduzcas no se recordará."],
        "The password is incorrect, or this user does not have administrator privileges.": ["パスワードが違うか、このユーザーに管理者権限がありません。", "密码不正确，或该用户没有管理员权限。", "La contraseña es incorrecta o este usuario no tiene privilegios de administrador."],
        "Update Check": ["更新チェック", "更新检查", "Comprobación de actualizaciones"],
        "Check for updates on a schedule": ["定期的に更新をチェックする", "定期检查更新", "Buscar actualizaciones periódicamente"],
        "Frequency": ["頻度", "频率", "Frecuencia"],
        "Every Day": ["毎日", "每天", "Cada día"],
        "Every Week": ["毎週", "每周", "Cada semana"],
        "Every Month": ["毎月", "每月", "Cada mes"],
        "Day of Week": ["曜日", "星期", "Día de la semana"],
        "Day of Month": ["日", "日期", "Día del mes"],
        "Day %ld": ["%ld日", "%ld 日", "Día %ld"],
        "Time": ["時刻", "时间", "Hora"],
        "When updates are found": ["更新が見つかったとき", "发现更新时", "Cuando haya actualizaciones"],
        "Upgrade Automatically": ["自動でアップグレードする", "自动升级", "Actualizar automáticamente"],
        "The check runs while BrewDeck is open; turn on “Keep running after the window is closed” to have it run in the background. If the Mac is asleep or BrewDeck is closed at the scheduled time, the check runs the next time BrewDeck is running. Checking also brings Homebrew itself up to date, because that is how Homebrew fetches package information. Automatic upgrades cover formulae only; casks are left for you to upgrade.": ["チェックはBrewDeckの起動中に行われます。バックグラウンドで動かすには、「ウインドウを閉じても終了しない（常駐する）」をオンにしてください。予定の時刻にMacがスリープ中、またはBrewDeckが終了していた場合は、次にBrewDeckが動いているときに実行します。チェックの際にHomebrew本体も最新になります（パッケージ情報の取得と一体になっているためです）。自動アップグレードの対象はフォーミュラのみで、Caskは手動でのアップグレードになります。", "检查会在 BrewDeck 运行期间进行；如需在后台运行，请开启“关闭窗口后继续运行”。如果到了预定时间 Mac 处于睡眠状态或 BrewDeck 已退出，则会在下次 BrewDeck 运行时执行。检查时 Homebrew 本身也会更新到最新版本，因为获取软件包信息与此是一体的。自动升级仅针对 Formula，Cask 需手动升级。", "La comprobación se realiza mientras BrewDeck está abierto; activa «Seguir abierto al cerrar la ventana» para que se ejecute en segundo plano. Si a la hora programada el Mac está en reposo o BrewDeck está cerrado, se ejecutará la próxima vez que BrewDeck esté abierto. La comprobación también actualiza el propio Homebrew, porque así es como obtiene la información de los paquetes. La actualización automática solo incluye fórmulas; los casks debes actualizarlos tú."],
        "In months with fewer days, the check runs on the last day of the month.": ["日数の少ない月は、月末に実行します。", "在天数较少的月份，将在当月最后一天执行。", "En los meses con menos días, se ejecuta el último día del mes."],
        "Next check: %@": ["次回のチェック: %@", "下次检查：%@", "Próxima comprobación: %@"],
        "Last check: %@": ["前回のチェック: %@", "上次检查：%@", "Última comprobación: %@"],
        "Check Now": ["今すぐチェック", "立即检查", "Comprobar ahora"],
        "Checking…": ["チェック中…", "正在检查…", "Comprobando…"],
        "Homebrew Updates": ["Homebrewの更新", "Homebrew 更新", "Actualizaciones de Homebrew"],
        "Homebrew was updated from %@ to %@.": ["Homebrew本体を %@ から %@ に更新しました。", "Homebrew 已从 %@ 更新到 %@。", "Homebrew se actualizó de %@ a %@."],
        "Upgraded %ld packages: %@": ["%ld件をアップグレードしました: %@", "已升级 %ld 个软件包：%@", "Paquetes actualizados (%ld): %@"],
        "Some upgrades failed. Open BrewDeck to try again.": ["一部のアップグレードに失敗しました。BrewDeckを開いてやり直してください。", "部分升级失败。请打开 BrewDeck 重试。", "Algunas actualizaciones fallaron. Abre BrewDeck para reintentar."],
        "Updates available for %ld packages: %@": ["%ld件のパッケージに更新があります: %@", "%ld 个软件包有可用更新：%@", "Hay actualizaciones para %ld paquetes: %@"],
        "No updates found.": ["更新はありませんでした。", "未发现更新。", "No se encontraron actualizaciones."],
        "The update check failed.": ["更新のチェックに失敗しました。", "检查更新失败。", "La comprobación de actualizaciones falló."],
        "%@ and %ld more": ["%@ ほか%ld件", "%@ 等另外 %ld 个", "%@ y %ld más"],
        "Check Only": ["チェックのみ", "仅检查", "Solo comprobar"],
        "Show a banner on screen": ["画面にバナーを表示する", "在屏幕上显示横幅", "Mostrar un aviso en pantalla"],
        "With the banner off, updates are shown only by the red dot on the menu bar icon and the badge on the Dock icon.": ["バナーを切っている間は、メニューバーのアイコンの赤丸と、Dockのアイコンのバッジだけで更新を知らせます。", "关闭横幅后，仅通过菜单栏图标上的红点和程序坞图标上的标记来提示更新。", "Con el aviso desactivado, las actualizaciones solo se indican con el punto rojo del icono de la barra de menús y el globo del icono del Dock."],
        "The banner appears at the top right of the screen for 10 seconds. Click it to open BrewDeck.": ["バナーは画面の右上に10秒間表示されます。クリックするとBrewDeckが開きます。", "横幅会在屏幕右上角显示 10 秒。点按即可打开 BrewDeck。", "El aviso aparece en la esquina superior derecha de la pantalla durante 10 segundos. Haz clic en él para abrir BrewDeck."],
        "Show Test Banner": ["バナーを試す", "显示测试横幅", "Mostrar aviso de prueba"],
        "This is a test banner.": ["これはテスト用のバナーです。", "这是一条测试横幅。", "Este es un aviso de prueba."],
    ]
}
