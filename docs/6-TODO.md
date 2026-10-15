# gm — TODO

未落地的改进，按编号顺序排。历史条目移到 git log。

编号：`G*` = gm 缺陷、`C*` = container、`U*` = 通用、`N.N` = 分节遗留。
状态图例：`⬜` 待办。
优先级：`P1` 高、`P2` 中、`P3` 低。

---

| #   | 优先级 | 问题                                                      | 备注                                                                                                          |
| --- | --- | ------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| G13 | P3  | `_CLASSIFY` 只看文件名 + sibling                             | 扩展性问题，无实际阻塞                                                                                                 |
| C2  | P2  | image key 是 `IMG:hello` 而非 file 路径                       | ——                                                                                                          |
| C4  | P2  | `RpmRuntimeResolver` 在 distroless 上静默返回空                | 静默失败                                                                                                        |
| C6  | P2  | `container/examples/i1/` 是 legacy dead example（同 6.1）   | 仍在树里                                                                                                        |
| C3  | P3  | installer 只支持 RPM                                       | ——                                                                                                          |
| C5  | P3  | `--no-cache=true --rm` 对开发流不友好                          | ——                                                                                                          |
| C7  | P3  | 无签名 / SBOM                                              | ——                                                                                                          |
| C8  | P3  | manifest 无 schema                                       | ——                                                                                                          |
| C9  | P3  | 直接调 docker 二进制、无 push                                   | ——                                                                                                          |
| U4  | P3  | 无 CHANGELOG / 版本号                                       | ——                                                                                                          |
| 2.2 | P2  | `make refresh` 三阶段串行                                    | 现在 gather 无竞争，可考虑合并阶段                                                                                        |
| 2.5 | P3  | 无全局 "dry-run everything" 模式                             | `gm deps` 已部分覆盖                                                                                              |
| 4.2 | P2  | 无 ADR                                                   | 载重决策目前散在注释里                                                                                                 |
| 4.3 | P2  | 无端到端架构图                                                 | ——                                                                                                          |

---

## 已解决（本轮）

- **G29** `make prereq` 往系统 / uv 管理的 Python 里装（`--user`），PEP 668 的机器上报
  `externally-managed-environment`；补 `--break-system-packages` 会覆盖发行版 / uv 的包，pip < 23.0.1
  也不认这个选项 → `production/tools/prereq.sh`：装进当前激活的 venv，否则创建 `<tree>/.venv`
  （`GM_VENV`；PATH 上有 uv 就用 uv，否则挑第一个 ≥ 3.12 的 python 做 `python -m venv` + pip），失败时删掉
  本次建的半成品；env.mk 把 `GM_VENV/bin` 放到 PATH 最前，`make` / `precheck.sh` / `gm` 不用 activate；
  目标扫描跳过隐藏目录与 `GM_VENV`；CI precheck job 改用 `make prereq`（不再手抄包列表）。不自动下载 uv
- **G30** `make precheck` 本地与 CI 不一致：外层 make 的 `MAKEFLAGS`（`-s`）传进 precheck，`V=1` 失效，
  leg G 恒失败（CI 直接跑脚本所以没暴露）→ precheck.sh 清掉 `MAKEFLAGS`；没有 javac/jar 的机器上
  check 12（把 SKIP 行当输出）、leg K（show 会列出被跳过的 java 目标）、leg M 误报 → 按工具链判断
- **G31** `EXCLUDE_DIR` 是目录名、在任意深度剪枝：用户树里任何 `tools/`、`make/`、`build/`、`container/`
  下的 `.mk` 被静默跳过；覆盖它又漏写 `production` 时框架自己的 `.mk` 变成目标 → 改为路径（相对 `PROJ_TOP`
  或绝对，支持 `*/gen` 这类 `find -path` 模式），只在该位置剪枝；`ADMIN_DIR` / `GM_OUT` / `GM_VENV` / 隐藏目录
  固定剪枝；gm 仓库自己的 `backup container customization note` 移到顶层 Makefile（precheck leg W）
- **G32** 一个未完成的 `.mk` 拖垮所有人：语法错误 / `$(error)` 让依赖扫描整体中止，任何目标都编不了；
  重名或与 gm 目标同名时连 `make list` / `help` 都跑不了；include 片段（`common.mk`）被当成可执行目标；
  缺源文件报成链接器错误 → lib / exe / test / go / java 扫描失败只把自己排除（`_GM_SCAN_FAILED`，每次
  make 重扫直到通过，构建它时报错），import / pkg 仍然中止；`_` 开头的文件 / 目录不是目标（片段、暂存）；
  名字冲突对 `help list distclean prereq precheck` 只警告，错误列出冲突路径；链接 / ar 前指出缺的源文件
  （precheck check 10、leg X）
- `make show` 的二进制 / 库 / go 视图去掉 `links` 列：和 `depends on` 重复，表格太宽
- CI 超时加大：precheck 5→15、dep-idempot 10→20（冷缓存实测 9.5 分钟）、Rocky 容器内的 build / test /
  dep-graph / incremental 15→25、coverage 20→30

- **G14** 目标名与同名目录 / 文件冲突时静默跳过 → 目标名 `.PHONY`；子目录源文件、同名源文件可编；
  `-D` 里带引号 / 撇号的 flag 在 stamp 与 cdb 中保持原样（`_sq`）；`.d` 原子写入 + `.DELETE_ON_ERROR`
- **G15** `make <t> SUB_TARGET=clean` 连依赖一起清 → 只清该目标；缺 `go` / `javac` 时这些目标在目标表
  源头剔除（`_GM_NO_GO` / `_GM_NO_JAVA`，各有一条 `SKIP` 行），pkg 缺 `rpmbuild` 只跳过 rpm 步；`rpmbuild` 失败打印日志末尾；
  `elf-rpath.py` 放不下 RPATH 时失败；`jq` 变成可选（没有就没有 compile_commands.json）
- **G28** 编译期不再用 `find` 找输入：生成头文件由 `.mk` 的 `HEADER_GEN` 列出；java 目标改用
  `<name>.java.mk` 后缀分类，`JAVASOURCE` 必须显式列出（闲置的 `.h.in` / `.java` 不再被编译或改变分类）
- **G16** 框架 flag 里的产品私有内容（`common/inc`、`cmrepo`、`-DRTP_64BIT`…）删除，项目在顶层
  Makefile 用 `PROJECT_CPPFLAGS/_CFLAGS/_CCFLAGS/_LDFLAGS` 设置全局 flag；`-m64` 随 `gcc -dumpmachine`；
  `env.mk` 的 Solaris 时代变量清理；每目标 `CXX_STD := c++20` 现在真的生效
- **G17** 可重现构建跨目录 / 跨主机：`-ffile-prefix-map`、Go `-buildid=`、versionstamp 时间随
  `SOURCE_DATE_EPOCH`、`BUILD_HOST` 统一驱动头文件 / versionstamp / rpm BuildHost（Rocky 8 / 9、
  Ubuntu 24.04 实测逐文件哈希一致）
- **G18** pkg YAML 模式补齐：scriptlet、`provides/conflicts/obsoletes`、作用域 `requires_*`、`epoch/url/vendor/packager`、
  `autoreqprov`、文件 `flags`（config/noreplace/doc/license）、`dirs`、`ghosts`
- **G19** `make coverage` 的 exclude 不再误伤位于 `build` 目录下的仓库，exe 有超时；`make test` 有单测超时；
  `go list` 查不到源文件时给出警告
- **U1** README 精简 → 从 ~1200 行拆到 ~270 行，把 landing 场景保留、深度内容全部指向 USER_GUIDE，加了系统依赖 apt/dnf 一行命令
- **G4** 重名 `.mk` 静默失败 → project.mk 在 SET_TARGET 前扫描 basename 冲突，$(error) 列出所有涉及路径 + 各自的 type 和 artefact 路径
- **G8** 框架自测 → precheck.sh 追加 5 个 make-层 check：nested-gm 拒绝、重名 `.mk`、坏 `-l`、二次 make 幂等、CDB 生成
- **G2** `-lFOO` 拼错的友好诊断 → 挪进 target.c.mk 的 DRY_RUN 分支（只在 `make deps` 或 .mk 触碰后刷 depend.mk 时打），发出 $(warning) 而非 $(error)；系统 lib 目录预先 snapshot 到 `GM_SYS_LIBS`（project.mk 一次 `$(shell)`），每目标 O(1) 集合比对，不再 wildcard
- **2.3** `depUpdate.py` Go/Java 覆盖 → depgo.sh 之前只读 `.GoFiles` 漏掉了 cgo 项目（`.CgoFiles`/`.CFiles`/`.HFiles`/...）；补齐后 gcgo（现在的 example/cgo 的 tmcrc）这类 cgo 目标能被增量检测捕获
- **cosmetic** `o=` deprecation 警告删除 → env.mk 直接静默别名。之前用 `MAKELEVEL==0 && MAKE_RESTARTS==""` 双 gate 只在顶层首解析打，但在 nested make 场景下依旧漏打；与其半成品不如没有

---

## 下一步排期

**P2**

1. 4.2 ADR + 4.3 架构图（README/USER_GUIDE 拆分已完成）
2. C6 删掉 `container/examples/i1/`、C2/C4 容器侧收尾
3. 2.2 `make refresh` 阶段合并

---

## 明确不做（by design）

- **用文件时间戳而不是内容哈希触发重编。** 目标文件依赖全部框架 `.mk`（改 `Makefile` /
  `project.mk` 会全量重编）、新增 / 删除目标会全量重扫依赖图，这是刻意的：简单、保守，
  宁可多编不能少编。大工程靠 ccache 兜底。
- **默认 `-Werror` + 严格告警集。** 这是产品默认策略；放宽用 `WARN_LEVEL=` 或在项目
  Makefile 里 `PROJECT_CCFLAGS += -Wno-error=...`。
- **编译器升级不自动触发重编。** 升级编译器是重大变更，由人手动清理（`make clean` /
  `make distclean`）。
- **不给树加锁。** 同一棵树同一时刻只跑一个 `make`（IDE 自动构建与终端构建不要同时进行）。

- **让 gm 直接构建容器镜像。** 分层是刻意的：gm 只负责自己的依赖图（源码
  → obj → lib → exe → rpm），到 rpm 就停。镜像构建由 sibling 的
  `container/` 工具负责，它通过 hooks 收集自己的依赖，并按需消费 gm 已
  emit 的 `.dep.json`；两侧都用同一份 `pydep` Python 库来合成全局视图。
  gm 不需要看到镜像层；container 是"看得到全部"的那一层。这样 gm 的核心
  代码路径不必知道 Docker 的存在，也不用为了镜像构建拉入 docker CLI /
  registry 认证 / SBOM 之类的外部依赖。
