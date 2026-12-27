#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <filesystem>
#include <string>
#include <vector>

// Der Host hat eine eigene App-ID, ein Symbol und eine Signatur. Die private
// Python-Laufzeit liest ausschließlich die Suchpfade aus python313._pth.
int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int) {
    namespace fs = std::filesystem;
    SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX | SEM_NOOPENFILEERRORBOX);
    SetCurrentProcessExplicitAppUserModelID(L"ViciousSIDPlayer.Windows");
    std::wstring path(32768, L'\0');
    auto count = GetModuleFileNameW(nullptr, path.data(), DWORD(path.size()));
    if (!count || count >= path.size()) return 1;
    path.resize(count);
    const auto root = fs::path(path).parent_path();
    const auto python = root / L"python";
    if (!SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_DEFAULT_DIRS) ||
        !AddDllDirectory(python.c_str())) return 1;
    const auto module = LoadLibraryExW((python / L"python313.dll").c_str(), nullptr,
        LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
    if (!module) return 1;
    using PythonMain = int (__cdecl *)(int, wchar_t **);
    const auto run = reinterpret_cast<PythonMain>(GetProcAddress(module, "Py_Main"));
    if (!run) return 1;
    int argc = 0;
    auto **args = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (!args) return 1;
    std::wstring isolated = L"-I", noBytecode = L"-B", mode = L"-m", app = L"vicious_sid.app";
    std::vector<wchar_t *> argv{args[0], isolated.data(), noBytecode.data(), mode.data(), app.data()};
    argv.insert(argv.end(), args + 1, args + argc);
    argv.push_back(nullptr);
    const auto result = run(int(argv.size() - 1), argv.data());
    LocalFree(args);
    return result;
}
