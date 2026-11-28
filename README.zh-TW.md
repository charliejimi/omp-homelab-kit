# OMP Homelab Kit

[English](README.md)

這是一套可重現、重視安全的安裝工具，協助讀者在 Ubuntu 家用實驗室 VM 中執行
官方 [OMP coding agent](https://github.com/can1357/oh-my-pi)。讀者使用自己的
provider 帳號或 API key；本套件不接觸憑證內容。

這是獨立的社群專案，與 OMP、Cursor、Canonical 或 Microsoft 沒有從屬或背書關係。

## 套件內容

- Ubuntu 24.04 與 26.04 適用、固定版本並驗證 SHA-256 的 OMP 安裝器。
- 不讀取憑證內容的安裝驗證腳本。
- 選用的 Windows Hyper-V Gen 2 VM 與隔離 host-only 網路工具。
- 英文與繁體中文的安裝、provider 登入及排錯指南。
- Shell、PowerShell 安全性與祕密掃描測試。

本 repo 不包含 VM image、Ubuntu ISO、provider key、session、模型資料或私人
extension。

## 在既有 Ubuntu VM 快速安裝

```bash
git clone https://github.com/charliejimi/omp-homelab-kit.git
cd omp-homelab-kit
./scripts/install-omp.sh --enable-ssh
./scripts/verify-omp.sh --expect-ssh
```

開啟新的 shell，執行 `omp`，再於 OMP 內輸入 `/login` 選擇 provider。Cursor
使用者可選官方 Cursor 登入流程。API key 除了格式正確，也必須具備目標服務權限；
`permission_denied` 代表帳號或服務授權問題，不是安裝器故障。

## 建立 Hyper-V homelab

需要已啟用 Hyper-V 的 Windows 10/11 Pro 或 Enterprise，以及系統管理員權限。
工具遇到既有 VM 或虛擬磁碟時會停止，不會覆寫。

```powershell
git clone https://github.com/charliejimi/omp-homelab-kit.git
Set-Location omp-homelab-kit
.\windows\Get-UbuntuIso.ps1
```

接著依照[繁體中文完整指南](docs/guide.zh-TW.md)或
[English guide](docs/guide.md)建立 VM、安裝 Ubuntu、設定 host-only 網路並加入
SSH alias。

## 固定版本

`config/versions.json` 是支援的 Ubuntu 安裝媒體與 OMP binary 的唯一版本來源。
檔案大小與 SHA-256 全部吻合後才會安裝。升級版本時應透過經過審查的 pull
request 更新 manifest。

## 安全性

使用 `sudo` 或系統管理員權限執行腳本前，請閱讀
[SECURITY.md](SECURITY.md)。不要把 API key 貼到 issue、命令列參數、書籍截圖或
repo 檔案中。

## 授權

本套件自行撰寫的腳本與文件採 MIT License。下載的第三方軟體保留其原始授權；
詳見 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
