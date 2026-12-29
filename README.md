# CangjieTeacher

CangjieTeacher 用仓颉实现 Cangjie-HumanEval 的教师端工作流。它读取任务清单，调用指定模型生成代码，在隔离的工作目录中用 `cjpm` 验证，记录每次尝试，并把可复用的经验整理成候选规则、技能和知识条目。

Teacher 可以根据验证反馈多次修复同一题。Student 评测则按每题首次作答统计 pass@1。两者的结果需要分开解读。

## 当前验证结果

截至 2026-12-30，代码基线为 `4de2de7`。该版本通过文件捕获子进程输出，避免并发读取管道时丢失内容或误报编码错误。

| 验证对象 | 结果 | 如何解读 |
| --- | --- | --- |
| Teacher 测试包 | 311 / 311 通过 | 覆盖代码行为，另有 12 项输出捕获专项验证 |
| 本地 CLI 端到端测试 | 通过 | 使用模拟 Codex，检查执行、恢复、运行锁和目录隔离 |
| 下游 Student 的 Base pass@1 | 158 / 164（96.34%） | GLM-5.2，2026-12-04 正式评测 |
| 下游 Student 的 Base 与 Plus 联合通过率 | 156 / 164（95.12%） | 同一份首次作答同时通过两组测试 |

这轮 Student 使用 CKB 的 `api-facts-reviewed-r1-20261202` 知识库，共 7,833 条记录。后续 R27 本地快照有 8,039 条记录，尚未用它重测 Student。上表的 Student 分数不能用来推断 Teacher 的首次作答通过率。

## 快速验证

以下步骤适用于 Apple Silicon macOS。使用仓颉 SDK 1.0.0，并将 `MAGIC_PATH` 指向包含 stdx 1.0.0.1 的 CangjieMagic 根目录。依赖路径见 [cjpm.toml](cjpm.toml)。先设置 `CANGJIE_SDK_ROOT` 和 `MAGIC_PATH`，再从仓库根目录执行。

```bash
source "${CANGJIE_SDK_ROOT:?请设置仓颉 SDK 根目录}/envsetup.sh"
export MAGIC_PATH="${MAGIC_PATH:?请设置 CangjieMagic 根目录}"
export DYLD_LIBRARY_PATH="$MAGIC_PATH/libs/cangjie-stdx-mac-aarch64-1.0.0.1/darwin_aarch64_llvm/dynamic/stdx:$CANGJIE_HOME/runtime/lib/darwin_aarch64_llvm:/opt/homebrew/opt/openssl@3/lib:${DYLD_LIBRARY_PATH:-}"

(cd cli && cjpm build -i)
./cli/target/release/bin/main --help
sh test/cli_e2e.sh
```

[端到端脚本](test/cli_e2e.sh) 创建临时数据集和模拟模型进程，无需真实模型凭据。成功时会输出 `teacher runId=e2e total=1 complete=1`，随后继续验证恢复和异常路径。以脚本最终退出码 0 为通过标准。

要运行完整测试包，请在仓库根目录执行以下命令。根包构建静态库，测试用例在独立的 `test` 包中。

```bash
cjpm clean && cjpm build -i
(cd test && cjpm clean && cjpm build -i && cjpm test -j 1)
```

## 使用自己的任务清单

先准备清单、可信校验值和任务目录。即使只运行一题，清单仍需按顺序包含 `CJ-HUMANEVAL-000` 到 `CJ-HUMANEVAL-163`，且所有记录使用相同的数据集版本。校验值按清单的非空行以 LF 连接后的内容计算 SHA-256，末尾不追加换行。详见[清单解析与校验](src/teacher_dataset_manifest.cj)。

以下示例假定已设置环境变量。将 `MANIFEST` 指向 JSONL 清单，`CHECKSUM` 设为数据发布方提供的校验值，`DATASET` 指向各题目录的父目录。每道题的起始工程和验证文件分别放在 `starter/` 与 `tests/`。

```bash
teacher="$PWD/cli/target/release/bin/main"
"$teacher" manifest-check --manifest "${MANIFEST:?}" --checksum "${CHECKSUM:?}"
"$teacher" hash-directory --starter-root "${DATASET:?}/CJ-HUMANEVAL-000/starter"
```

下面的命令会调用真实 Codex，可能产生模型费用。请先配置可用的 Codex CLI。当前 `run` 命令要求显式指定 `gpt-5.6-sol`。将 `ARTIFACTS` 设为仓库外的绝对路径，确保父目录已存在，且输出目录本身不是符号链接。

```bash
"$teacher" run --manifest "$MANIFEST" --checksum "$CHECKSUM" \
  --repo-root "$PWD" --root "${ARTIFACTS:?}" --local-only \
  --starter-root "$DATASET" --tests-root "$DATASET" \
  --codex "$(command -v codex)" --model gpt-5.6-sol \
  --run-id first-check --case-id CJ-HUMANEVAL-000
```

- `--local-only` 约束运行产物的存放位置。真实模型调用仍可能访问网络。
- 单题验证完成后，移除 `--case-id` 并使用新的 `--run-id` 可启动整批任务。恢复中断的同一批任务时保留原运行 ID 和输入。
- `runs/<run-id>/completed.manifest` 记录已完成的任务。程序校验运行身份和输入后才复用结果。不要把原始模型输出、参考答案或私有验证材料提交到 Git。

## 从失败记录到候选知识

| 步骤 | 命令或入口 | 作用 |
| --- | --- | --- |
| 构建候选 | `failure-knowledge-build`、`failure-assets-build` | 将分类结果与证据整理成可验证的候选材料 |
| 审核与复验 | `failure-assets-revalidate`、`failure-assets-approve` | 检查候选内容、哈希及审核决定 |
| 组合上下文 | `context-seed-build`、`candidate-combine` | 将规则、技能和知识组合为下游候选上下文 |

生成候选后还需经过审核和下游 CKB 的导入、版本绑定及验证。只有使用明确知识版本重新完成独立评测，才能报告新的 Student 成绩。

相关实现见 [CLI 参数与命令分发](src/teacher_cli.cj)、[运行器](src/teacher_runner.cj)、[验证器](src/teacher_verifier.cj)、[知识条目](src/teacher_knowledge_atom.cj)及[输入输出契约](schemas/teacher-contracts.schema.json)。

## 许可

本项目采用 [MIT License](LICENSE.txt)。
