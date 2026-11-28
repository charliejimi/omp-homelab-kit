# OMP homelab 繁體中文指南

有兩種起點：

1. 使用您已信任的 Ubuntu Server VM。
2. 透過 Windows Hyper-V 建立專用 Ubuntu Server VM。

兩條路徑的結果相同：OMP 由非 root Linux 使用者執行、provider 認證留在 OMP
內，SSH 則走私人 host-only 網路。

## 需求

Guest：

- x86-64 的 Ubuntu Server 24.04 或 26.04。
- 至少 4 GB RAM 與 40 GB 磁碟；建議 8 GB RAM 與 80 GB。
- 可透過 HTTPS 連到固定版本的 OMP 下載位置。
- 一個具備 `sudo` 的一般使用者。

選用的 Hyper-V host：

- 已啟用 Hyper-V 的 Windows 10/11 Pro 或 Enterprise。
- 建立 VM 與 virtual switch 所需的系統管理員權限。
- 至少 8 GB 可用 RAM，以及足以容納 80 GB dynamic VHDX 的空間。

## 路徑 A：安裝到既有 Ubuntu VM

以未來要執行 OMP 的一般使用者登入，不要切換成 root。

```bash
sudo apt-get update
sudo apt-get install -y ca-certificates git
git clone https://github.com/charliejimi/omp-homelab-kit.git
cd omp-homelab-kit
./scripts/install-omp.sh --enable-ssh
./scripts/verify-omp.sh --expect-ssh
```

開啟新的 shell，讓 `~/.local/bin` 進入 `PATH`，然後啟動：

```bash
omp
```

在 OMP 內輸入 `/login`、選擇 provider 並完成登入。安裝器不會取得憑證。

## 路徑 B：建立 Hyper-V VM

### 1. 下載並驗證 Ubuntu ISO

以一般 Windows 使用者開啟 PowerShell：

```powershell
git clone https://github.com/charliejimi/omp-homelab-kit.git
Set-Location omp-homelab-kit
.\windows\Get-UbuntuIso.ps1 -Version 26.04.1
```

需要 Ubuntu 24.04 LTS 時改用 `-Version 24.04.5`。如果目的檔已存在，工具只會
驗證；checksum 不同時會停止，不會覆寫。

### 2. 建立 VM

另開一個「以系統管理員身分執行」的 Windows PowerShell，回到 repo 後執行：

```powershell
$iso = "$HOME\Downloads\omp-homelab\ubuntu-26.04.1-live-server-amd64.iso"
.\windows\New-OmpHomelabVm.ps1 -IsoPath $iso
```

預設值：

- VM：`Omp-Homelab`
- Generation 2，啟用 Ubuntu 適用的 Secure Boot
- 2 顆 virtual CPU
- 固定 8 GB RAM
- 80 GB dynamic VHDX
- Hyper-V `Default Switch` 提供對外連線
- 專用 `Omp-Homelab-Internal` switch，host 為 `192.168.250.1/24`
- 建議 guest 位址 `192.168.250.3/24`

工具會把不含祕密的連線資料寫到
`~/Hyper-V/Omp-Homelab/vm-info.json`。若 VM 名稱、VHDX、輸出檔或網路設定與
既有資源衝突，會在修改前停止。

### 3. 安裝 Ubuntu

在 VM console：

1. 選擇一般 Ubuntu Server 安裝。
2. 使用完整虛擬磁碟與 LVM。
3. 建立自己的 Linux 帳號與高強度密碼。
4. 勾選 OpenSSH Server。
5. 不要匯入其他機器的憑證或 session。
6. 完成安裝後關閉 guest。

關機後，在 elevated PowerShell 卸載 ISO，並把虛擬磁碟設成第一開機裝置：

```powershell
Set-VMDvdDrive -VMName Omp-Homelab -Path $null
$disk = Get-VMHardDiskDrive -VMName Omp-Homelab |
    Where-Object ControllerLocation -eq 0 |
    Select-Object -First 1
Set-VMFirmware -VMName Omp-Homelab -FirstBootDevice $disk
Start-VM -Name Omp-Homelab
```

### 4. 設定私人 guest 位址

從 `vm-info.json` 讀取 `hostOnlyMacAddress`。在 Ubuntu console clone 本 repo，
並把該 MAC 傳給 guest 工具：

```bash
git clone https://github.com/charliejimi/omp-homelab-kit.git
cd omp-homelab-kit
./scripts/configure-hostonly.sh \
  --mac 00:15:5d:01:02:03 \
  --address 192.168.250.3/24
```

範例 MAC 必須換成您自己的值。工具只設定 MAC 相符的介面，而且不新增 default
gateway；對外流量仍使用 Hyper-V Default Switch。

### 5. 建立 SSH alias

回到 Windows repo：

```powershell
.\windows\Add-OmpHomelabSshConfig.ps1 `
    -HostName 192.168.250.3 `
    -User YOUR_LINUX_USER `
    -GenerateKey
```

工具建立 SSH config，但不會傳送 private key。執行畫面印出的 public-key
安裝命令，輸入一次 Linux 密碼後即可連線：

```powershell
ssh omp-homelab
```

### 6. 安裝並驗證 OMP

透過 SSH：

```bash
cd ~/omp-homelab-kit
./scripts/install-omp.sh --enable-ssh
./scripts/verify-omp.sh \
  --expect-ssh \
  --expect-address 192.168.250.3/24
```

重新開啟 shell，執行 `omp`。

## Provider 認證

請在 OMP 內使用 `/login`，避免祕密出現在安裝命令、Git history、截圖或 shell
history。

Cursor 請選官方 Cursor 流程。帳號或 API key 還必須具備目標服務權限。若請求在
token 使用量為 0 時立即回覆 `permission_denied`，先確認帳號的服務權限，不要
重裝 OMP。

自訂 OpenAI-compatible endpoint 請依 OMP 最新 provider 文件設定，並透過環境
變數引用憑證。不要把真實 key 或私人 endpoint commit 到 repo。

## 更新

本套件刻意固定 OMP 版本。升級時，先把 `config/versions.json` 更新到已審查的
upstream release，再重跑安裝器。若直接使用 OMP 自己的 updater，binary 會離開
manifest 固定狀態；在套件更新前，`verify-omp.sh` 會回報版本或 checksum 不同。

## 移除

只移除本套件安裝的 binary：

```bash
rm -f "$HOME/.local/bin/omp"
```

OMP 的 session、設定與憑證位於 `~/.omp`。刪除該目錄前請先備份需要的內容。
Guest 腳本不會刪除 VM 或 VHDX。

## 常見問題

### `permission_denied`

Provider 已收到憑證，但拒絕授權。確認 key 屬於正確 provider、仍有效，並且具有
目標服務或模型權限。

### `omp: command not found`

開啟新的 login shell，或執行：

```bash
export PATH="$HOME/.local/bin:$PATH"
```

### Host-only SSH 無法連線

開啟 VM console：

```bash
ip -br -4 address
sudo netplan generate
sudo netplan apply
systemctl status ssh --no-pager
```

確認 `/etc/netplan/90-omp-homelab-hostonly.yaml` 的 MAC 與 Hyper-V adapter
相同。

### Hyper-V helper 拒絕繼續

既有 VM、磁碟、輸出檔或衝突 switch 位址都會視為受保護資料。請改用新名稱或
root，或自行檢查並清理舊資源；工具不會代為刪除。
