// Frida 快速验证脚本：在 X 进程内把 wired/other 接口报成 wifi
// frida -U -f com.atebits.Tweetie2 -l spoof-network-type.js

const NW_WIFI = 1;
const NW_WIRED = 3;
const NW_OTHER = 5;

const usesSym = Module.findExportByName('Network', 'nw_path_uses_interface_type');
const typeSym = Module.findExportByName('Network', 'nw_interface_get_type');
if (!usesSym || !typeSym) {
    console.log('[!] Network symbols not found');
} else {
    const origUses = new NativeFunction(usesSym, 'bool', ['pointer', 'int']);
    const origType = new NativeFunction(typeSym, 'int', ['pointer']);

    Interceptor.replace(usesSym, new NativeCallback((path, type) => {
        const wired = origUses(path, NW_WIRED);
        const other = origUses(path, NW_OTHER);
        if (wired || other) {
            if (type === NW_WIFI) return 1;
            if (type === NW_WIRED || type === NW_OTHER) return 0;
        }
        return origUses(path, type) ? 1 : 0;
    }, 'bool', ['pointer', 'int']));

    Interceptor.replace(typeSym, new NativeCallback((iface) => {
        const t = origType(iface);
        return (t === NW_WIRED || t === NW_OTHER) ? NW_WIFI : t;
    }, 'int', ['pointer']));

    console.log('[+] hooks installed');
}
