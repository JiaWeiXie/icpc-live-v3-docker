# ICPC Live v3 — Docker 部署指南

[**English README**](README.md)

以 Docker 容器化部署 [ICPC Live v3](https://github.com/icpc/live-v3)，ICPC 程式競賽的即時直播覆蓋系統。本設定從 GitHub Releases 下載預建置 JAR 檔，在輕量容器中運行，支援開發模式與生產模式切換。

## 目錄

- [系統需求](#系統需求)
- [專案結構](#專案結構)
- [快速開始](#快速開始)
- [組態設定](#組態設定)
  - [環境變數 (.env)](#環境變數-env)
  - [Java 選項](#java-選項)
  - [設定檔目錄](#設定檔目錄)
- [開發模式與生產模式](#開發模式與生產模式)
  - [開發模式（預設）](#開發模式預設)
  - [生產模式](#生產模式)
- [常用操作](#常用操作)
  - [查看日誌](#查看日誌)
  - [重新啟動服務](#重新啟動服務)
  - [停止並移除容器](#停止並移除容器)
  - [修改檔案後重建映像](#修改檔案後重建映像)
  - [升級版本](#升級版本)
  - [更換連接埠](#更換連接埠)
- [架構概覽](#架構概覽)
  - [基底映像](#基底映像)
  - [執行流程](#執行流程)
  - [安全性設計](#安全性設計)
  - [健康檢查](#健康檢查)
- [網頁介面](#網頁介面)
- [驗證步驟](#驗證步驟)
- [疑難排解](#疑難排解)
  - [Docker 建置時 GID/UID 衝突](#docker-建置時-groupadd-gid-1000-already-exists)
  - [啟動時 unknown key 'url'](#啟動時-encountered-an-unknown-key-url)
  - [啟動時 advanced.json is outdated](#啟動時-advancedjson-is-outdated)
  - [Event feed 持續回傳 404](#event-feed-持續回傳-404)
  - [Emulation 卡在等待 Finalized](#emulation-卡在-waiting-for-contest-to-become-finalized)
- [參考資源](#參考資源)
- [授權](#授權)

## 系統需求

| 需求項目         | 最低版本         |
|------------------|-----------------|
| Docker Engine    | 20.10+          |
| Docker Compose   | V2（`docker compose`）|
| 網路連線         | 首次建置時需要（從 GitHub 下載 JAR） |

## 專案結構

```
icpc-live-v3/
├── .dockerignore          # Docker 建置時排除的檔案
├── .env                   # Docker Compose 環境變數
├── Dockerfile             # 容器映像定義
├── compose.yml     # 服務編排設定
├── entrypoint.sh          # 容器進入點腳本
├── README.md              # 英文說明文件
├── README.ZH.md           # 繁體中文說明文件（本檔案）
└── config/
    ├── advanced.json      # 覆蓋層進階設定
    ├── creds.json         # 生產模式認證設定
    └── settings.json      # 比賽資料來源設定
```

## 快速開始

```bash
# 1. 進入專案目錄
cd icpc-live-v3

# 2. 建置映像並啟動容器
docker compose up -d --build

# 3. 確認容器運行中
docker compose ps

# 4. 開啟瀏覽器存取
#    管理後台：http://localhost:8080/admin
#    覆蓋畫面：http://localhost:8080/overlay
```

預設以**開發模式**啟動，驗證功能已關閉（`--no-auth`）。

## 組態設定

### 環境變數 (.env)

`.env` 檔由 Docker Compose 自動讀取，可設定的變數如下：

| 變數名稱           | 預設值   | 說明                                       |
|--------------------|----------|--------------------------------------------|
| `LIVE_V3_VERSION`  | `3.5.0`  | 要下載和執行的 ICPC Live v3 版本號         |
| `HOST_PORT`        | `8080`   | 對映到容器 8080 埠的主機埠號               |
| `JAVA_OPTS`        | *（空白）* | 傳遞給應用程式的 JVM 參數                 |

範例 `.env`：

```env
LIVE_V3_VERSION=3.5.0
HOST_PORT=8080
# JAVA_OPTS=-Xmx1g -Xms512m
```

### Java 選項

JVM 記憶體設定透過 `JAVA_OPTS` 環境變數控制。

- **未設定或為空白時**：entrypoint 腳本會套用預設值 `-Xmx512m -Xms256m`。
- **明確設定時**：使用您提供的值。

若要自訂，請在 `.env` 中取消註解並編輯 `JAVA_OPTS`：

```env
JAVA_OPTS=-Xmx1g -Xms512m
```

### 設定檔目錄

`config/` 目錄以 bind mount 方式掛載至容器的 `/app/config`，包含以下檔案：

#### `config/settings.json`

比賽資料來源設定。預先填入設定，或以空物件 `{}` 啟動後透過管理後台設定。

**DOMjudge 範例** — DOMjudge 提供 [CLICS 相容的 Contest API](https://www.domjudge.org/docs/manual/main/contest-api.html)：

```json
{
  "type": "clics",
  "feeds": [
    {
      "source": {
        "url": "https://domjudge.example.com/api",
        "login": "admin",
        "password": "secret"
      },
      "contestId": "external-id"
    }
  ]
}
```

- `url`：DOMjudge API 根路徑（僅到 `/api`，不含 contest 路徑）。
- `contestId`：比賽 ID（可至 `https://domjudge.example.com/api/v4/contests` 查詢 `External ID`）。
- `login` / `password`：需具備 **API reader** 或 **Admin** 角色的 DOMjudge 帳號。

> **注意**：v3.5.0 起 CLICS 設定格式已改為 `feeds` 陣列結構，舊版的 `url` / `login` / `password` 平面格式已不適用。

**回放已結束的比賽（Emulation 模式）** — 若要模擬回放一場已結束並 finalize 的比賽，可加上 `emulation` 設定：

```json
{
  "type": "clics",
  "feeds": [
    {
      "source": {
        "url": "https://domjudge.example.com/api",
        "login": "admin",
        "password": "secret"
      },
      "contestId": "external-id"
    }
  ],
  "emulation": {
    "speed": 10,
    "startTime": "2026-01-01 09:00"
  }
}
```

| Emulation 參數         | 說明                                                   |
|------------------------|--------------------------------------------------------|
| `speed`                | 回放倍速。`1` = 即時，`10` = 10 倍速，`50` = 快速跑完 |
| `startTime`            | 模擬比賽的開始時間                                     |
| `useRandomInProgress`  | （選填，預設 `true`）是否隨機模擬提交的 in-progress 狀態 |

> **重要**：Emulation 模式要求比賽在 DOMjudge 中已被 **finalize**，否則系統會持續等待。

其他支援的資料來源類型（Codeforces、PCMS 等）請參考 [live-v3 官方文件](https://github.com/icpc/live-v3)。

#### `config/advanced.json`

覆蓋層進階顯示設定。以 `[]`（空陣列）啟動即使用預設值，也可在執行時透過管理後台調整。

> **注意**：v3.5.0 起格式從物件 `{}` 改為陣列 `[]`。若使用舊格式，應用程式會自動產生 `advanced.json.upgraded` 檔案，請以升級後的內容取代原檔。

#### `config/creds.json`

**生產模式**下用於保護管理後台的認證檔案。預設內容：

```json
{
  "cds_password": "CHANGE_ME"
}
```

> **警告**：啟用生產模式前，務必將 `CHANGE_ME` 替換為強密碼。

## 開發模式與生產模式

### 開發模式（預設）

Dockerfile 預設的 `CMD` 包含 `--no-auth` 旗標，管理後台無需驗證即可存取，適合本機測試與開發。

```bash
# 直接啟動即可，無需額外設定
docker compose up -d --build
```

容器內實際執行的指令：

```
java -Xmx512m -Xms256m -jar /app/live-v3.jar \
  --config-directory=/app/config --no-auth -p 8080
```

### 生產模式

啟用驗證功能需覆寫預設的 `CMD`，方法是取消 `compose.yml` 中 `command` 行的註解。

1. **在 `config/creds.json` 中設定強密碼**：

   ```json
   {
     "cds_password": "在此填入您的強密碼"
   }
   ```

2. **編輯 `compose.yml`**——取消 `command` 行的註解：

   ```yaml
   services:
     live-v3:
       # ...
       command: ["--config-directory=/app/config", "--creds=/app/config/creds.json", "-p", "8080"]
   ```

3. **重新啟動服務**：

   ```bash
   docker compose up -d
   ```

管理後台（`/admin`）現在需要輸入密碼才能存取。

## 常用操作

### 查看日誌

```bash
# 即時追蹤日誌
docker compose logs -f

# 顯示最後 100 行
docker compose logs --tail 100
```

### 重新啟動服務

```bash
docker compose restart
```

### 停止並移除容器

```bash
# 停止並移除容器（主機上的 config 檔案不受影響）
docker compose down
```

### 修改檔案後重建映像

修改了 `Dockerfile`、`entrypoint.sh`，或需要重新下載 JAR 時：

```bash
docker compose up -d --build
```

### 升級版本

1. 編輯 `.env`，設定新版本號：

   ```env
   LIVE_V3_VERSION=3.6.0
   ```

2. 重建並重啟：

   ```bash
   docker compose up -d --build
   ```

這會從 GitHub Releases 下載新版 JAR，並建立以版本號標記的新映像。

### 更換連接埠

編輯 `.env`：

```env
HOST_PORT=9090
```

重啟服務：

```bash
docker compose up -d
```

現在可透過 `http://localhost:9090` 存取應用程式。

## 架構概覽

### 基底映像

- **`eclipse-temurin:17-jre`** — 由 Adoptium 提供的 Debian-based OpenJDK 17 JRE。選用原因為廣泛相容性與穩定的 glibc 支援。

### 執行流程

```
主機                          容器
────                          ────
docker compose up
  └─► Dockerfile
        ├─ apt-get install curl, tini
        ├─ 建立非 root 使用者 (appuser)
        └─ 從 GitHub Releases 下載 live-v3.jar
              │
              ▼
        tini (PID 1)
          └─► entrypoint.sh
                └─► java $JAVA_OPTS -jar live-v3.jar [CMD 參數...]
                      │
                      ├─ /admin    （管理後台）
                      └─ /overlay  （直播覆蓋畫面）
```

### 安全性設計

- **非 root 執行**：應用程式以 `appuser`（UID 1000）身份運行，而非 root。
- **Tini init 系統**：[Tini](https://github.com/krallin/tini) 作為 PID 1 運行，確保正確的訊號轉發與殭屍行程回收。
- **最小化安裝套件**：基底 JRE 映像之外僅安裝 `curl`（供健康檢查使用）和 `tini`。

### 健康檢查

Docker Compose 設定了健康檢查，定期輪詢根路徑：

```
curl -f http://localhost:8080/ || exit 1
```

| 參數           | 數值  |
|----------------|-------|
| 檢查間隔       | 30 秒 |
| 逾時時間       | 10 秒 |
| 重試次數       | 3 次  |
| 啟動等待時間   | 15 秒 |

查看健康狀態：

```bash
docker inspect --format='{{.State.Health.Status}}' icpc-live-v3
```

## 網頁介面

| 介面     | 網址                            | 說明                                           |
|----------|---------------------------------|------------------------------------------------|
| 管理後台 | `http://localhost:8080/admin`   | 比賽設定、Widget 控制、版面預設                |
| 覆蓋畫面 | `http://localhost:8080/overlay` | 透明覆蓋層，供 OBS 等直播軟體擷取             |

> 若已更改 `HOST_PORT`，請將 `8080` 替換為您設定的埠號。

### 搭配 OBS Studio 使用

1. 在 OBS 中新增一個**瀏覽器來源（Browser Source）**。
2. 將網址設為 `http://localhost:8080/overlay`。
3. 將寬度和高度設為與直播解析度一致（例如 1920x1080）。
4. 確認**「不可見時關閉來源」**選項為取消勾選狀態。

## 驗證步驟

部署完成後，依照以下步驟驗證：

```bash
# 1. 建置映像
docker compose build

# 2. 啟動容器
docker compose up -d

# 3. 確認容器狀態
docker compose ps

# 4. 觀察啟動日誌——確認 Ktor 引擎在 8080 埠啟動
docker compose logs -f

# 5. 測試端點
curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/admin
# 預期回應：200

curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/overlay
# 預期回應：200

# 6. 正常關閉
docker compose down
```

## 疑難排解

### 啟動時 `Encountered an unknown key 'url'`

```
JsonDecodingException: Encountered an unknown key 'url' at element: $
```

**原因**：v3.5.0 起 `settings.json` 的 CLICS 設定格式已變更，不再使用扁平的 `url` / `login` / `password` 欄位。

**舊格式（不適用於 v3.5.0+）**：

```json
{
  "type": "clics",
  "url": "https://domjudge.example.com/api/v4/contests/mycontest",
  "login": "admin",
  "password": "secret"
}
```

**新格式（v3.5.0+）**：

```json
{
  "type": "clics",
  "feeds": [
    {
      "source": {
        "url": "https://domjudge.example.com/api/v4",
        "login": "admin",
        "password": "secret"
      },
      "contestId": "external-id"
    }
  ]
}
```

注意 `url` 僅需 API 根路徑（到 `/api` 為止），contest ID 改由 `contestId` 欄位單獨指定。

### 啟動時 `advanced.json is outdated`

```
SerializationException: It looks like, your advanced.json is outdated.
Upgraded version is stored in advanced.json.upgraded
```

**原因**：v3.5.0 起 `advanced.json` 的格式從物件 `{}` 改為陣列 `[]`。

**解法**：將 `advanced.json` 的內容從 `{}` 改為 `[]`，或直接用應用程式自動產生的 `advanced.json.upgraded` 取代原檔：

```bash
cp config/advanced.json.upgraded config/advanced.json
```

### Event feed 持續回傳 404

```
WARN: Got 404 Not Found from http://domjudge.example.com/api/v4/contests/xxx/event-feed
```

**原因**：`contestId` 不正確，DOMjudge 中不存在該 contest。

**解法**：查詢 DOMjudge 可用的 contest 列表：

```bash
curl -u admin:password https://domjudge.example.com/api/v4/contests
```

回傳的 JSON 中每個 contest 的 `id` 欄位即為正確的 `contestId`。

### Emulation 卡在 `Waiting for contest to become Finalized`

```
Waiting for contest to become Finalized to start emulation.
Current status is {"type":"over",...}
```

**原因**：比賽已結束（`over`）但尚未被 **finalize**（確認最終結果）。Emulation 模式要求比賽狀態必須為 `finalized`。

**解法**：在 DOMjudge 中 finalize 該比賽：

1. **透過網頁介面**：登入 DOMjudge Jury 介面 → 進入比賽頁面 → 點擊 **Finalize** 按鈕
2. **透過 API**：
   ```bash
   curl -X PUT "https://domjudge.example.com/api/v4/contests/mycontest/finalize" \
     -u admin:password \
     -H "Content-Type: application/json" \
     -d '{"comment":"finalized","b":0}'
   ```

Finalize 後，live-v3 會自動偵測到狀態變更並開始回放。

### 容器啟動後立即退出

查看日誌尋找錯誤訊息：

```bash
docker compose logs
```

常見原因：
- **建置時 JAR 下載失敗**：確認該版本存在於 [GitHub Releases](https://github.com/icpc/live-v3/releases)。使用 `docker compose build --no-cache` 重新建置。
- **埠號衝突**：其他服務正在使用 8080 埠。請在 `.env` 中更改 `HOST_PORT`。

### 記憶體不足錯誤

在 `.env` 中增加 JVM 堆積記憶體：

```env
JAVA_OPTS=-Xmx2g -Xms1g
```

重啟服務：`docker compose up -d`。

### 設定修改後未生效

`config/` 目錄以 bind mount 方式掛載，主機上的修改會立即反映至容器內。但部分設定可能需要重啟才能生效：

```bash
docker compose restart
```

### 健康檢查失敗

啟動期間健康檢查可能會失敗（15 秒的啟動等待時間可容納此情況）。若持續失敗：

```bash
# 確認應用程式是否正在運行
docker compose exec live-v3 curl -f http://localhost:8080/

# 查看詳細健康資訊
docker inspect --format='{{json .State.Health}}' icpc-live-v3 | python3 -m json.tool
```

### 無法從其他機器存取

Docker 預設綁定至 `0.0.0.0`，因此服務應可從網路上的其他機器存取。請確認：
- 防火牆規則允許設定的埠號通過。
- 使用主機的 IP 位址，而非 `localhost`。

## 參考資源

- [ICPC Live v3 GitHub 儲存庫](https://github.com/icpc/live-v3)
- [ICPC Live v3 釋出版本](https://github.com/icpc/live-v3/releases)
- [Eclipse Temurin Docker 映像](https://hub.docker.com/_/eclipse-temurin)
- [Tini — 輕量容器 init 系統](https://github.com/krallin/tini)
- [Docker Compose 官方文件](https://docs.docker.com/compose/)

## 授權

本 Docker 部署設定以原樣提供。ICPC Live v3 由 [ICPC Foundation](https://icpc.global/) 維護——授權條款請參考[上游儲存庫](https://github.com/icpc/live-v3)。
