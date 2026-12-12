// Runs as the original user. Only Inno Setup requests elevation.
#include <windows.h>
#include <bcrypt.h>
#include <shellapi.h>

#include <array>
#include <filesystem>
#include <string>

namespace fs = std::filesystem;

namespace {
struct Handle {
  HANDLE value;
  ~Handle() {
    if (value && value != INVALID_HANDLE_VALUE) CloseHandle(value);
  }
};

bool Matches(HANDLE file, const std::wstring& expected, LONGLONG size) {
  LARGE_INTEGER length{};
  if (!GetFileSizeEx(file, &length) || length.QuadPart != size ||
      size <= 0 || expected.size() != 64) return false;
  BCRYPT_ALG_HANDLE algorithm = nullptr;
  if (!BCRYPT_SUCCESS(BCryptOpenAlgorithmProvider(
          &algorithm, BCRYPT_SHA256_ALGORITHM, nullptr, 0))) return false;
  BCRYPT_HASH_HANDLE hash = nullptr;
  bool ok = BCRYPT_SUCCESS(
      BCryptCreateHash(algorithm, &hash, nullptr, 0, nullptr, 0, 0));
  std::array<BYTE, 65536> buffer{};
  while (ok) {
    DWORD read = 0;
    ok = ReadFile(file, buffer.data(), static_cast<DWORD>(buffer.size()),
                  &read, nullptr) != FALSE;
    if (!ok || !read) break;
    ok = BCRYPT_SUCCESS(BCryptHashData(hash, buffer.data(), read, 0));
  }
  std::array<BYTE, 32> digest{};
  ok = ok && BCRYPT_SUCCESS(BCryptFinishHash(
                 hash, digest.data(), static_cast<ULONG>(digest.size()), 0));
  if (hash) BCryptDestroyHash(hash);
  BCryptCloseAlgorithmProvider(algorithm, 0);
  if (!ok) return false;
  std::wstring actual;
  for (BYTE byte : digest) {
    actual += L"0123456789abcdef"[byte >> 4];
    actual += L"0123456789abcdef"[byte & 15];
  }
  return actual == expected;
}

bool Install(const fs::path& setup, const std::wstring& digest, LONGLONG size,
             const fs::path& app) {
  // Deny writes, deletion and directory renames from hashing through Setup.
  Handle directory{CreateFileW(setup.parent_path().c_str(), GENERIC_READ,
      FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING,
      FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT, nullptr)};
  if (directory.value == INVALID_HANDLE_VALUE ||
      (GetFileAttributesW(setup.parent_path().c_str()) & FILE_ATTRIBUTE_REPARSE_POINT))
    return false;
  Handle file{CreateFileW(setup.c_str(), GENERIC_READ, FILE_SHARE_READ,
      nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr)};
  if (file.value == INVALID_HANDLE_VALUE || !Matches(file.value, digest, size))
    return false;

  const bool perUser = fs::exists(app / L"per-user.install");
  SHELLEXECUTEINFOW launch{};
  launch.cbSize = sizeof(launch);
  launch.fMask = SEE_MASK_NOCLOSEPROCESS | SEE_MASK_NOASYNC | SEE_MASK_FLAG_NO_UI;
  launch.lpVerb = perUser ? L"open" : L"runas";
  launch.lpFile = setup.c_str();
  launch.lpParameters = perUser
      ? L"/CURRENTUSER /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /NOCLOSEAPPLICATIONS"
      : L"/ALLUSERS /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /NOCLOSEAPPLICATIONS";
  launch.nShow = SW_SHOWNORMAL;
  if (!ShellExecuteExW(&launch) || !launch.hProcess) return false;
  Handle process{launch.hProcess};
  DWORD code = 1;
  return WaitForSingleObject(process.value, INFINITE) == WAIT_OBJECT_0 &&
         GetExitCodeProcess(process.value, &code) && code == 0;
}
}  // namespace

int APIENTRY wWinMain(HINSTANCE, HINSTANCE, wchar_t*, int) {
  int count = 0;
  auto args = CommandLineToArgvW(GetCommandLineW(), &count);
  if (!args || (count != 6 && count != 7)) return 1;
  const DWORD pid = wcstoul(args[1], nullptr, 10);
  const fs::path setup(args[2]), marker(args[5]);
  const std::wstring digest(args[3]);
  const auto size = _wtoi64(args[4]);
  const bool restart = count == 7 && std::wstring(args[6]) == L"restart";
  LocalFree(args);
  if (!setup.is_absolute() || setup.filename() != L"Setup.exe" ||
      marker != setup.parent_path().parent_path() / L"update.pending" ||
      setup.parent_path().filename().wstring().find(L"update-") != 0) return 1;

  Handle parent{OpenProcess(SYNCHRONIZE, FALSE, pid)};
  if (parent.value && WaitForSingleObject(parent.value, 60000) != WAIT_OBJECT_0)
    return 1;
  if (!parent.value && GetLastError() != ERROR_INVALID_PARAMETER) return 1;

  wchar_t path[MAX_PATH];
  const auto length = GetModuleFileNameW(nullptr, path, MAX_PATH);
  if (!length || length >= MAX_PATH) return 1;
  const auto app = fs::path(path).parent_path();
  CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  const bool success = Install(setup, digest, size, app);
  DeleteFileW(setup.c_str());
  RemoveDirectoryW(setup.parent_path().c_str());
  // Failure leaves the marker for the next launch, including cancelled UAC.
  if (success) DeleteFileW(marker.c_str());
  if (restart) {
    ShellExecuteW(nullptr, L"open", (app / L"streamkit.exe").c_str(),
                  nullptr, app.c_str(), SW_SHOWNORMAL);
  }
  CoUninitialize();
  return success ? 0 : 1;
}
