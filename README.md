# .github

[![CI](https://github.com/dope-corp/.github/actions/workflows/ci.yaml/badge.svg?event=pull_request)](https://github.com/dope-corp/.github/actions/workflows/ci.yaml)

dope-corp のリポジトリが共通で使う設定です。各リポジトリは、ここの Renovate preset・reusable workflow・mise のタスクを版を固定して参照し、Renovate の更新 PR で新しい版を取り込みます。issue・PR の雛形と `SECURITY.md` は、organization の既定として自動で適用されます。

| ファイル                                                                               | 内容                                                                                                                                                   |
| -------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `renovate-preset.json`                                                                 | Renovate の共通設定                                                                                                                                    |
| `.github/workflows/reusable-gitleaks.yaml`                                             | 履歴全体の secret スキャン                                                                                                                             |
| `.github/workflows/reusable-pr-title.yaml`                                             | PR タイトル (と squash merge の commit title) を commitlint で検査する                                                                                 |
| `.github/workflows/reusable-claude.yaml`                                               | issue・コメント・レビューの `@claude` に Claude Code が応答する                                                                                        |
| `.github/workflows/reusable-claude-sweep.yaml`                                         | 前回成功した run 以降の差分を Claude Code がレビューし、指摘を `claude-sweep` label の issue にする                                                    |
| `.github/workflows/reusable-bundler.yaml`                                              | bundler を使うリポジトリで、`Gemfile.lock` に新しく入る gem の公開日を確かめ、gem を入れて動くことを確かめる                                           |
| `.github/workflows/reusable-pub.yaml`                                                  | Flutter / Dart のリポジトリで、`pubspec.lock` に新しく入る package の版の公開日を確かめる                                                              |
| `.github/workflows/reusable-actions-lint.yaml`                                         | workflow を zizmor と arbitre で online の検査込みで検査する                                                                                           |
| `.github/workflows/reusable-mise-lock.yaml`                                            | `mise.toml` を変えた PR で `mise.lock` (Flutter では `pubspec.lock` も) を作り直し、PR のブランチに commit する。Gradle wrapper の checksum も合わせる |
| `.github/workflows/reusable-testflight.yaml`                                           | iOS アプリを mise のタスクでビルド・署名し、TestFlight へ上げる                                                                                        |
| `ios-signing/install-keychain.sh` / `ios-signing/remove-keychain.sh`                   | iOS アプリの署名に使う一時 keychain を作る・消す mise のタスク                                                                                         |
| `.github/ISSUE_TEMPLATE/` / `.github/PULL_REQUEST_TEMPLATE.md` / `.github/SECURITY.md` | 自前のファイルを持たないリポジトリ (private を含む) に適用される organization の既定                                                                   |

新しいリポジトリは [dope-corp/template](https://github.com/dope-corp/template) から作り、下の「使い方」に従ってここを参照します。

## 使い方

### Renovate preset

`.github/renovate.json` (ルートの `renovate.json` でもよい) で preset を tag で固定して参照し、リポジトリ固有の設定だけを足します。Renovate が tag の更新 PR を作ります。

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["github>dope-corp/.github:renovate-preset#v2.2.0"],
  "packageRules": []
}
```

preset は、自動で merge する更新を公開から 7 日たった版に限ります (このリポジトリのファイルの更新を除く)。脆弱性の alert による更新は Renovate の 7 日の猶予の対象外で、自動では merge しません (パッケージマネージャ側の猶予で止まるときの扱いは「公開から 7 日未満の脆弱性の修正」)。lock file を作り直す `lockFileMaintenance` は、Renovate が上がる版の公開日を検査できないので、preset では有効にしません。使うのは、パッケージマネージャ自身が 7 日の猶予を強制できるときだけです。npm CLI だけを使うリポジトリ (`package-lock.json` だけがあり、pnpm・Yarn の lock file が無い) なら、npm manager だけで、`minimumReleaseAgePackageManagerSync` (Renovate では experimental) と一緒に有効にします。Renovate は lock file を作り直す npm に猶予を守らせ、守らせられるときだけ待たずに PR を作ります。lock file と同じディレクトリの `.npmrc` に `min-release-age` が無ければ、Renovate が `--before` で 7 日前の日時を渡します。`min-release-age` があれば npm がその値を守るので、Renovate は `--before` を渡さず、値が 7 以上で、`constraints` で npm が 11.10 (`min-release-age` を読む最初の版) 以上に限られるときだけ PR を作ります。満たさなければ PR を作らず、Dependency Dashboard に pending として出します。手元の npm 11.10 以上の `npm install` にも猶予をかけるには、下の例のように `.npmrc` に `min-release-age=7` を書き (`min-release-age-exclude` は書かない。書いた package は猶予なしで lock file に入る)、Renovate のために `constraints` も指定します。

```json
{
  "constraints": { "npm": ">=11.10.0" },
  "npm": {
    "lockFileMaintenance": { "enabled": true },
    "minimumReleaseAgePackageManagerSync": true
  },
  "packageRules": [
    {
      "matchManagers": ["npm"],
      "matchUpdateTypes": ["lockFileMaintenance"],
      "automerge": true,
      "automergeType": "pr"
    }
  ]
}
```

更新の PR を作るのは日曜 9 時から月曜 9 時 (JST) までの 24 時間で (脆弱性の alert による PR は時間帯を待たない)、1 時間あたりの PR の数は制限しません。GitHub App の Renovate は、Renovate の PR が 1 つも merge されていないリポジトリを 1 日 1 回しか動かさない ([Mend の job scheduling](https://docs.renovatebot.com/mend-hosted/job-scheduling/)) ので、24 時間より短い時間帯ではその 1 回が当たらず、その週の PR が作られないことがあり、PR が merge されないまま次の週も同じことが起きます。merge 済みのリポジトリでも、この時間帯に 1〜2 回しか動かない週があり、数を制限すると、その週の PR の一部 (最後に回る lock file maintenance 等) が作られません。

preset は、利用側の `mise.toml` にある次の 2 つも更新します。v1 系から上げる PR (major なので自動では merge されない) では、同じ PR で、リポジトリ側にある `op` の旧来の設定 (`customDatasources` の `onepassword-cli`、`custom.onepassword-cli` の rule と manager、mise manager の `op` を無効にする rule) と、`[plugins]` を更新する独自の manager と rule を消します。残すと preset の設定を上書きし、`op` の版を取れなくなったり、同じ plugin の PR が 2 つできたりします。

- `op` (1Password CLI): mise manager が版を取る先には公開日が無いので、1Password の公式のリリース履歴ページから公開日付きで取り、7 日の猶予をかけます。
- `[plugins]` で commit に固定した plugin (`<name> = "https://github.com/<owner>/<repo>#<commit SHA>"`): main の最新の commit への更新を、Dependency Dashboard で承認してから単独の PR にします。plugin のコードは tool の install 時と PR の CI (`mise lock` 等) で実行され、公開日も無いので、Dashboard の項目から差分を読んで承認し、自動では merge しません。承認は更新先の commit ごとで、PR を merge する前に plugin の main が進むと、新しい commit の承認を求められます。古い PR は、そのブランチに手を加えていなければ Renovate が閉じ、手を加えていれば残ります。vfox の plugin を使う tool (`android-sdk`・`op` 等) は、この形で固定します。

### 公開から 7 日未満の脆弱性の修正

Renovate の `minimumReleaseAge` を外しても、パッケージマネージャ自身の猶予 (`.npmrc` の `min-release-age`、Gemfile の source の `cooldown`) は外れず、公開から 7 日未満の修正版では lock file を作れません。npm では Renovate が 7 日たつまで修正の PR を作らず、bundler では PR の lock file を更新できません。待てないときは、Dependabot alert で対象の package・影響を受ける版・最初の修正版を確かめ、修正版の package だけを猶予から外して lock file を作り直し、PR にして人が merge します。どちらの flag もその実行にだけ効き、`.npmrc` や Gemfile には書きません (書くと以後の更新にも猶予がかからない)。

npm (`--min-release-age-exclude` は npm 11.17 以上で使える。`--package-lock-only` と `--ignore-scripts` で、lock file を確かめ終えるまで依存とプロジェクトの script を動かさない):

```sh
# 修正版が今の範囲 (package.json・親の依存・overrides) に収まる
npm update <package> --package-lock-only --ignore-scripts --min-release-age-exclude=<package>
# 直接の依存で、package.json の範囲を修正版へ上げる (範囲の書き方は今のものに揃え、版を固定している依存には --save-exact を付ける)
npm install '<package>@<範囲>' --package-lock-only --ignore-scripts --min-release-age-exclude=<package>
# 間接的な依存で、package.json の overrides に修正版以上の範囲を書いた
npm install --package-lock-only --ignore-scripts --min-release-age-exclude=<package>
```

`--min-release-age-exclude` が外すのは指定した package だけで、その依存には猶予が残ります。修正版の依存が 7 日未満の版しか許さないと、解決に失敗するか、optional な依存 (OS ごとのバイナリ等) ならエラーにならずに lock file から抜けます。要る依存は flag を重ねて外します (glob も使える)。`--min-release-age=0` は全 package の猶予を外すので使いません。作った lock file は、`npm ls --package-lock-only --all <package>` で全ての経路が影響を受ける版の外にあることと、外した package の依存が抜けていないことを確かめます。

bundler:

```sh
bundle lock --update <gem> --conservative --cooldown 0
```

`--cooldown 0` はすべての gem に効き、`--conservative` は版を選べないので、`Gemfile.lock` の差分が対象の gem の最初の修正版だけかを確かめます。より新しい版が入ったら、Gemfile に一時的に `gem "<gem>", "= <修正版>"` を書いて同じコマンドを実行し、その行を消して `bundle lock` で Gemfile と揃えます (消しても lock された版は変わらない)。pub には猶予の仕組みが無いので、Renovate の PR をそのまま使えます。

`reusable-bundler.yaml` と `reusable-pub.yaml` の公開日の検査は、base の版が GitHub の reviewed advisory の対象で、新しい版がその advisory の最初の修正版 (`first_patched_version`) そのものなら、公開から 7 日未満でも通します。修正版より新しい版や、修正版とともに新しく入るほかの版は通さないので、修正版は advisory の最初の修正版を選びます。npm には CI の公開日の検査が無く、npm 自身の猶予だけが効きます。

### reusable workflow

呼び出し側の workflow には trigger・`concurrency` (`reusable-claude.yaml` では本体が持つ)・job の `permissions` を書き、本体を commit SHA で固定して呼びます。版はコメントで併記し、以後は Renovate が更新します。版の tag が指す commit SHA は `gh api repos/dope-corp/.github/commits/<tag> --jq .sha` で得られます。

```yaml
# .github/workflows/gitleaks.yaml
name: gitleaks
on:
  pull_request:
    types: [opened, synchronize, reopened]
permissions: {}
concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true
jobs:
  gitleaks:
    name: gitleaks
    permissions:
      contents: read
    uses: dope-corp/.github/.github/workflows/reusable-gitleaks.yaml@<commit SHA> # v2.2.0
    with:
      runs-on: '"self-hosted"'
      # renovate: depName=jdx/mise
      mise-version: 2026.11.8
```

| workflow                     | 呼び出し側の trigger                                                                                                                                                                                                                                       | 呼び出し側の job の `permissions`                                                              | 呼び出し側の `mise.toml` の `[tools]` に固定するもの |
| ---------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- | ---------------------------------------------------- |
| `reusable-gitleaks.yaml`     | `pull_request` (必要なら `schedule`)                                                                                                                                                                                                                       | `contents: read`                                                                               | `gitleaks`                                           |
| `reusable-pr-title.yaml`     | `pull_request` の `types: [opened, edited, synchronize, reopened, closed]`。job は `closed` で skip する                                                                                                                                                   | `contents: read`                                                                               | `prek`                                               |
| `reusable-claude.yaml`       | `issue_comment`・`pull_request_review_comment`・`issues`・`pull_request_review`                                                                                                                                                                            | `contents: write`・`pull-requests: write`・`issues: write`・`id-token: write`・`actions: read` | なし                                                 |
| `reusable-claude-sweep.yaml` | `schedule` と `workflow_dispatch`                                                                                                                                                                                                                          | `contents: read`・`actions: read`・`issues: write`                                             | `gh`                                                 |
| `reusable-bundler.yaml`      | `pull_request` の `paths` に `Gemfile`・`Gemfile.lock`・`mise.toml`・`mise.lock` と呼び出し側の workflow                                                                                                                                                   | `contents: read`                                                                               | `ruby`                                               |
| `reusable-pub.yaml`          | `pull_request` の `paths` に `<working-directory>/pubspec.lock` (リポジトリのルートからのパス。例 `src/pubspec.lock`) と呼び出し側の workflow                                                                                                              | `contents: read`                                                                               | `flutter`                                            |
| `reusable-actions-lint.yaml` | `pull_request` (`paths` に `.github/**`・`.pre-commit-config.yaml`・`mise.toml`・`mise.lock`) と `workflow_dispatch`                                                                                                                                       | `contents: read`                                                                               | `zizmor`・`arbitre`・`shellcheck`                    |
| `reusable-mise-lock.yaml`    | `pull_request` の `types: [opened, synchronize, reopened, closed]` と `paths` に `mise.toml` (Gradle wrapper を持つなら、その `gradle-wrapper.properties` のパス。例 `src/android/gradle/wrapper/gradle-wrapper.properties`)。job は `closed` で skip する | `contents: read` (push は GitHub App の token で行う)                                          | なし                                                 |
| `reusable-testflight.yaml`   | 配信する branch への `push` (例 `release/**`)、`workflow_dispatch`、`workflow_call`                                                                                                                                                                        | `actions: read`・`contents: read`                                                              | `fnox`・`ruby` と、ビルドに使うツール                |

本体は呼び出し側の `mise.toml` と `mise.lock` でツールを入れるので、上の列のツールを `[tools]` に固定して `mise.lock` に含めます (dope-corp/template から作ったリポジトリでは固定済み)。

共通の入力です (`reusable-claude.yaml` の入力は `runs-on` だけです)。

| 入力           | 内容                                                                                                                                                                                                                                                                                                                                                                                             |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `runs-on`      | job の `runs-on` に渡す値の JSON。既定は `"ubuntu-latest"`。self-hosted runner では `'"self-hosted"'` とし、OS やアーキテクチャのラベルを足さない。OS に依らない workflow では、ラベルを足すと、そのラベルを持つ runner の空きを待つだけになる。`reusable-bundler.yaml` には、gem の native extension のビルドに要る OS の runner (iOS の fastlane なら `'["self-hosted", "macOS"]'`) を指定する |
| `mise-version` | mise 本体の版。空なら、runner に残った版か、公開から 7 日たった最新版を使うので、実行の時期や runner で版が変わる。揃えるときは、上の例のように直前の行に `# renovate: depName=jdx/mise` を書いて指定する。preset が公開から 7 日たった版へ更新する                                                                                                                                              |

self-hosted runner では、PR のコード (`mise.toml` で入れるツールや pre-commit の hook) が自前の機器とネットワークの中で動き、job の実行中にそこから届く資格情報や内部のサービスに触れられます。その機器とネットワークは、job ごとに runner を作り直しても、同じ runner を使えるほかのリポジトリと共有されます。作り直さない runner では、さらにディスクと状態が job の後も残るので、そのコードを動かした跡が同じ runner の後の job にも影響しえます。そのため self-hosted runner は、外部の人の PR で workflow が動かず、その runner を使えるリポジトリのすべてに同じ人たちが書き込めるときだけ使います。それ以外は GitHub-hosted runner を使います。

check の名前は `<呼び出し側の job の name> / <本体の job の name>` (例: `gitleaks / gitleaks`) になるので、ruleset の required checks にはこの名前で書きます。`.github/arbitre.yaml` では、`forbidden-uses` の `allow` に `dope-corp/.github/.github/workflows/reusable-*` を足し (リポジトリ名だけでは通らない)、`required-checks` には書きません。arbitre は別リポジトリの reusable workflow の中を確かめられず、書くと `unreachable-required-check` で失敗するためです (arbitre 3.1.0 で確認)。

`reusable-gitleaks.yaml` は、共通の入力のほかに `timeout-minutes` (job の timeout の分数、既定 10) を受け取ります。履歴が大きく、空の runner で全履歴の clone に時間がかかるリポジトリで延ばします。

`reusable-pr-title.yaml` は、呼び出し側の `.pre-commit-config.yaml` にある commitlint の `commit-msg` hook (`id: commitlint`) が入れた commitlint で、`.config/commitlint.config.mjs` の規則を使って、PR タイトルと、squash merge で付く ` (#<番号>)` を足したタイトルを検査します。hook の `entry`・`args` は使いません。hook は dope-corp/template と同じく `language: node` で commitlint を入れる形にし、`mise.toml` で prek 0.5.1 以上 (`prek exec` と、hook の `env` を依存の install にも渡す挙動を使うため) を固定します。hook には、npm 11.10 以上を同梱する Node.js の版を `language_version` に `# renovate: depName=node` を付けて固定し、`env` で `npm_config_min_release_age: "7"` と `npm_config_ignore_scripts: "true"` を渡します。`language_version` が無いと、commitlint が引く依存を runner にある Node.js の npm が解決し、その npm が 11.10 未満なら 7 日の猶予がかかりません。`npm_config_ignore_scripts` は、commitlint の依存の install script が手元と runner で動かないようにします (commitlint とその依存は install script を要さない)。手元の commit と違い、`Merge branch ...`・`Revert ...` 等も commitlint の既定の除外 (`defaultIgnores`) を外して検査します。除外は workflow が外すので、呼び出し側の設定に `defaultIgnores` を書く必要はありません。

呼び出し側の `concurrency` は次のようにします。cancel された check run は同じ commit に残り、Renovate はそれを未完了とみなして自動 merge しません。そのため、同じ commit のまま起きる `edited` (タイトル・本文・base branch の編集) と、同じ commit のまま reopen されうる merge しない `closed` は、run ごとの group にして、ほかの run を cancel しないようにします。merge の `closed` は、merge の後も runner を待ち続ける run (`edited` の run を除く) を cancel するためだけに受け、job は skip します。

```yaml
concurrency:
  group: ${{ github.workflow }}-caller-${{ (github.event.action == 'edited' || (github.event.action == 'closed' && !github.event.pull_request.merged)) && github.run_id || github.event.pull_request.number }}
  cancel-in-progress: ${{ github.event.action == 'synchronize' || (github.event.action == 'closed' && github.event.pull_request.merged) }}
jobs:
  pr-title:
    name: pr-title
    if: ${{ github.event.action != 'closed' }}
```

`reusable-actions-lint.yaml` は、prek の hook が commit を GitHub API に依存させないよう offline で行う検査を、online の検査 (impostor commit・既知の脆弱な action・参照先の action の照会) を含めて行います。job は `zizmor` と `arbitre` で、設定は呼び出し側の `.github/zizmor.yml` と `.github/arbitre.yaml` を使います。

`reusable-mise-lock.yaml` は、`mise.toml` を変えた PR (主に Renovate のツールの更新) で、版は変えずに `mise lock` で `mise.lock` の checksum と URL を作り直し、PR のブランチに commit します。PR のブランチに `mise.lock` が無ければ、新しく作って commit します。`pub-working-directory` を渡すと、flutter の版が変わった PR ではそのディレクトリで `flutter pub get` を実行し、`pubspec.lock` も作り直します。

`distributionSha256Sum` を持つ `gradle-wrapper.properties` は、その値を `distributionUrl` の配布物の公式の checksum (`<distributionUrl>.sha256`) に合わせます。Renovate は `gradlew` を commit していないリポジトリ (Flutter の `android/` 等) では、Gradle の更新で `distributionUrl` だけを書き換え、checksum を前の版の値のまま残すためです。`distributionUrl` が `https://services.gradle.org/distributions/` の配布物でなければ失敗します。

PR のツールや SDK を実行する job (`mise-lock`) と、差分を検査して push する job (`push-lock-files`) を分けています。push に使う GitHub App の秘密鍵は、後者にだけ渡ります。後者は、次の変更以外を含む差分を拒否します。

- `mise.lock` と `pubspec.lock` の追加と内容の変更
- `.mise/locks/` の sidecar の追加・変更・削除。lockfile 形式 5 の `mise.lock` は、npm・PyPI のツールの依存グラフをここに書きます。呼び出し側の `.gitignore` は `.mise/locks/` を追跡します
- `gradle-wrapper.properties` の `distributionSha256Sum` の値の変更

2 つの job が同じ runner の状態を引き継ぐと分けた意味が無くなるので、runner は job ごとに作り直すもの (GitHub-hosted runner か、使い捨ての self-hosted runner) を使います。

push は GitHub App の token で行います。`GITHUB_TOKEN` の push では、次の CI が承認待ちになるためです。push するのは、PR のブランチの先端が処理した commit のままのときだけです。default branch と `release/**` を head にする PR と、fork からの PR には push しません。

`pull_request` 以外のイベントと `closed` では失敗します。呼び出し側は、PR を閉じた後も待機・実行している run を cancel するためだけに `closed` を受け、job は次のように skip します。PR の更新では、push している途中の run を止めないよう cancel しません。merge の `closed` では `github.ref` が base branch を指すので、`concurrency` の group は PR 番号で組みます。

```yaml
concurrency:
  group: ${{ github.workflow }}-${{ github.event.pull_request.number }}
  cancel-in-progress: ${{ github.event.action == 'closed' }}
jobs:
  mise-lock:
    name: mise-lock
    if: ${{ github.event.action != 'closed' }}
```

入力は、共通の入力のほかに次のものです。`mise-version` は必須です (`mise lock` が書く内容は mise の版で変わるため)。

| 入力・secret               | 内容                                                                                                                                    |
| -------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| `pub-working-directory`    | flutter の版が変わったときに `pubspec.lock` を作り直すディレクトリ (リポジトリのルートからのパス。例 `src`)。空 (既定) なら作り直さない |
| `app-client-id`            | push する GitHub App の client ID (必須。例 `${{ vars.MISE_LOCK_APP_CLIENT_ID }}`)                                                      |
| `app-private-key` (secret) | push する GitHub App の秘密鍵 (必須)                                                                                                    |

1 つの workflow run で 1 回だけ呼びます (job 間で受け渡す artifact の名前が run の中で固定のため)。`pubspec.lock` の作り直しは pub の公開日の制限を受けないので、`pub-working-directory` を渡すリポジトリでは、`.github/renovate.json` で flutter の更新を自動 merge から外し (`matchDepNames: ["flutter"]` に `automerge: false`)、作り直した差分を人がレビューします。App は、push 先のリポジトリに `contents: write` で入れます。push の commit の author は `github-actions[bot]@users.noreply.github.com` なので、Renovate がこの commit で PR を編集済みとみなして rebase と自動 merge をやめないよう、呼び出し側の `.github/renovate.json` の `gitIgnoredAuthors` に入れます。

`reusable-bundler.yaml` は、Renovate の lock file maintenance のように `Gemfile.lock` だけを変える PR の gem の更新を、自動 merge の前に検証します。次を順に行います。

1. `Gemfile.lock` に新しく入る gem の版と `BUNDLED WITH` の bundler の版が、公開から `cooldown-days` 日たっていることを rubygems.org の API で確かめる。公開日時を取れない版と、取得元が rubygems.org でない版 (git・別の registry 等) も失敗にする。Gemfile の `source "https://rubygems.org", cooldown: 7` は bundler が版を選ぶときにだけ効き、公開日時を取れない版 (compact index が使えず full index に fallback したとき等) を除外しないため。リリース等のほかの job が gem を入れる runner の platform はこの workflow からは分からず、bundler は `Gemfile.lock` に無い platform 版も入れうるので、版の公開日はその版のすべての platform 版のうち最も新しいもので判定する。そのため、使う platform 版が古くても、ほかの platform 版の公開から `cooldown-days` 日たっていなければ失敗する。新しい gem のコードが install で動く前に止めるため、最初に行う。比べる元は、PR では PR を base に merge した commit の親 (merge 先の base)、PR の無い run (`workflow_dispatch` 等) では default branch の最新の commit で、比べる元に `Gemfile.lock` が無ければ (新しく足す・移す PR)、すべての版を確かめる。default branch 自身で動かしたときは比べる版が無いので、検査せずに warning を出す
2. `install-command` で gem を入れる
3. `smoke-command` があれば実行し、gem が動くことを確かめる

job 全体に `BUNDLE_FROZEN=true` を設定し (呼び出し側の `.bundle/config` がこれを打ち消していれば失敗する)、`Gemfile.lock` と合わない Gemfile を再解決せずに失敗させ、`bundle exec` も `Gemfile.lock` を書き換えずに動かします。入力は、共通の入力のほかに次のものがあります。

| 入力                | 内容                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| ------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `working-directory` | `Gemfile` と `Gemfile.lock` があるディレクトリ (必須)。コマンドもここで実行する                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| `install-command`   | gem を入れるコマンド (必須)。`BUNDLE_FROZEN` を打ち消さない (`.bundle/config` や `BUNDLE_APP_CONFIG` で frozen を外さない) こと。外すと、公開日を確かめていない版で再解決されうる。リリース等のほかの workflow と同じコマンド (mise の task 等) にすると、ここで検証した bundler と gem の版がそのまま使われる。gem が揃った runner では `bundle check` が手元の bundler で通り、`BUNDLED WITH` の版の bundler を取得しないので、`bundle install` を常に実行し、`bundle exec` が動かす bundler の版を `BUNDLED WITH` と比べて、違えば失敗させる |
| `smoke-command`     | gem を入れた後に実行するコマンド (例: `mise exec ruby -- bundle exec fastlane --version`)。空なら実行しない                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| `cooldown-days`     | 公開から求める日数 (既定 7)。Gemfile の `cooldown` と揃える                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |

上の表の `paths` は、check を ruleset の required checks にしない前提です。`paths` を絞ると対象外の PR ではこの workflow が起動しないので、required checks にすると、その PR は check が pending のまま merge できません。required checks にするときは `paths` を絞らずに起動し、検査を通らない版 (advisory の最初の修正版でない、公開から 7 日未満の版等) をあえて入れる PR は ruleset の bypass で merge します。

job の mise は `ruby` だけを使えるようにする (`MISE_ENABLE_TOOLS: ruby`) ので、コマンドは `ruby` 以外の mise のツールを使えません。1. は、公開から 7 日未満でも advisory の最初の修正版なら通します (「公開から 7 日未満の脆弱性の修正」)。advisory を引くために `GITHUB_TOKEN` で GitHub の API を呼びます。

`reusable-pub.yaml` は、PR の `pubspec.lock` に新しく入る package の版 (追加・版の変更・取得元の変更。直接と間接の依存を問わない) が、公開から `cooldown-days` 日 (既定 7) たっていることを pub.dev の API で確かめます。pub には公開日で版を絞る仕組みが無く、Renovate の preset の `minimumReleaseAge` は更新する直接依存の版にしか効かないので、Renovate が `pubspec.lock` を作り直すと間接依存に公開から間もない版が入りえます。この check が失敗すると、preset の設定 (`platformAutomerge: false`) では Renovate が check の結果を見て PR を自動では merge しません。確かめた版のまま `cooldown-days` 日たてば、CI を再実行して通ります (Renovate が `pubspec.lock` を作り直すと、新しく公開された別の版が入って再び失敗しうる)。公開日時を取れない版と、pub.dev 以外から取る版 (git・path・別の registry) も失敗にします。Flutter SDK が供給する `sdk` の package は対象外です。比べる元は PR を base に merge した commit の親 (merge 先の base) なので、`pull_request` (`closed` を除く) からだけ呼べます。base に `pubspec.lock` が無ければ、すべての版を確かめます。確かめた版がそのまま入るのは、依存を `flutter pub get --enforce-lockfile` で入れる場合です。`reusable-bundler.yaml` と同じく、`paths` を絞るのは check を ruleset の required checks にしない前提です。入力は、共通の入力のほかに `working-directory` (`pubspec.lock` があるディレクトリ、必須) と `cooldown-days` です。公開から 7 日未満でも、advisory の最初の修正版は通します (「公開から 7 日未満の脆弱性の修正」)。

`pubspec.lock` を変えない PR では、flutter を入れずに数秒で成功します。そのため、依存を取得して実行する job (test・analyze・build) の `needs` に置き、公開日を確かめる前に PR の依存のコードを動かさないようにできます。このときは `paths` を絞らずに呼び、push や `workflow_dispatch` では呼ばないようにします (`pull_request` 以外では失敗するため)。

`reusable-testflight.yaml` は、iOS アプリを署名して TestFlight へ上げます。ビルドと署名の手順は呼び出し側の mise のタスクが持ち、本体は `pre-deploy-tasks` の各タスク → `install-gems` → `deploy-beta` → `deploy-metadata` の順に呼びます。呼び出し側は次のタスクを用意します。

- `install-gems`: fastlane 等の gem を入れる。
- `deploy-beta`: 環境変数 `BUILD_NUMBER` の build number でビルドし、署名して TestFlight へ上げる。`version` を渡したときは、アプリのバージョンが環境変数 `MARKETING_VERSION` で渡る。
- `deploy-metadata`: App Store Connect のストア掲載情報を更新する (`metadata: false` なら呼ばない)。

build number は本体が `deploy-beta` の直前に UTC の時刻 (`YYMMDDHHMM`) で決め、出力 `build-number` で返します。時刻なので、commit を足さずに次の分以降に配信し直しても増えます。同じ分に 2 つの配信が採番すると番号が重なるので、呼び出し側は `concurrency` を `group: testflight` と `queue: max` にして、配信を 1 つずつ走らせます。`secrets` で `FNOX_AGE_KEY` (署名と App Store Connect の secret を暗号化した `fnox.toml` の復号鍵) を受け取ります。

入力は、共通の入力のほかに次のものです。`runs-on` の既定は `["self-hosted", "macOS", "ARM64"]` です。Rosetta で動く x64 の runner では、mise が事前ビルド済みの ruby を取得できないためです。

| 入力               | 内容                                                                                                                                                                                                      |
| ------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `timeout-minutes`  | job の timeout (分)。既定 60                                                                                                                                                                              |
| `version`          | アプリのバージョン (`X.Y.Z`)。渡すと環境変数 `MARKETING_VERSION` でタスクに渡る。空なら渡さない (タスクがアプリの設定の値を使う)                                                                          |
| `fetch-depth`      | checkout する履歴の深さ (0 以上の整数)。既定 1。`pre-deploy-tasks` が tag や履歴を読むなら 0                                                                                                              |
| `pre-deploy-tasks` | `install-gems` の前に順に実行する mise のタスク (空白区切り。例 `test`)。環境変数 `GH_TOKEN` でこの job の token を受け取る。job の権限 `actions: read` は、このタスクが workflow の run を読むためのもの |
| `metadata`         | TestFlight へ上げた後に `deploy-metadata` を呼ぶか。既定 `true`                                                                                                                                           |

`reusable-claude.yaml` は、リポジトリの owner か organization の member が `@claude` と書いたときだけ Claude を動かします。fork の PR では動きません (`claude-code-action` の既定)。ほかの人が書いた本文やコメントも Claude が読み、その中の指示に従うおそれがあるので、内容を確かめてから呼びます。commit とコメントは [Claude GitHub App](https://github.com/apps/claude) の token で行います (organization の全リポジトリに導入済み)。secret `CLAUDE_CODE_OAUTH_TOKEN` は、public リポジトリでは organization secret を使い、private リポジトリでは `claude setup-token` で発行した token をリポジトリの secret に登録します。同じ issue・PR への依頼は、本体が 1 つずつ順に動かします。待てる依頼は 1 つで、さらに依頼すると待っていた方が取り消されます。呼び出し側は次のようにします。

```yaml
# .github/workflows/claude.yaml
name: Claude Code
# 直列化は本体の job の concurrency が担う
# arbitre ignore=concurrency-limits
on:
  issue_comment:
    types: [created]
  pull_request_review_comment:
    types: [created]
  issues:
    types: [opened]
  pull_request_review:
    types: [submitted]
permissions: {}
jobs:
  claude:
    name: claude
    permissions:
      contents: write
      pull-requests: write
      issues: write
      id-token: write
      actions: read
    uses: dope-corp/.github/.github/workflows/reusable-claude.yaml@<commit SHA> # v3.0.0
    secrets:
      CLAUDE_CODE_OAUTH_TOKEN: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
```

`reusable-claude-sweep.yaml` は、`secrets` で `CLAUDE_CODE_OAUTH_TOKEN` を受け取ります。レビューの起点は呼び出し側の workflow の前回成功した run なので、ほかの job を持たない専用の workflow から呼びます。default branch 以外の手動実行ではレビューしません。Claude (model は Opus) に事前に許可するコマンドは、差分と既存の issue を読むものだけです。Claude は指摘を JSON で返し、issue は Claude を動かさない後続の job が起票します。Claude の job の `GITHUB_TOKEN` は issue を読めるだけで、書けません。public リポジトリでは、Claude が悪用できる脆弱性と判定した指摘を、非公開での確認が要ることだけを書いた issue に workflow が置き換えます。変更されたファイルのうち、レビューの結果 (対象から除いた lock file・生成物・バイナリはその理由) を Claude が返さなかったものがあれば、その一覧を issue にします (次回の対象には入りません)。gh は runner のものではなく、呼び出し側の `mise.toml` で固定した版を使います。

### iOS の署名用の keychain

`ios-signing/install-keychain.sh` は、iOS アプリの配信で署名に使う一時 keychain を作り、配布用の証明書を入れて、ユーザーの keychain の検索リストの先頭に置きます。`ios-signing/remove-keychain.sh` は、その keychain があれば消し、消せなければ失敗します。provisioning profile の配置は、アプリによって数が違うので、利用側のタスクで行います。

利用側は `mise.toml` で mise の remote task として commit SHA で固定して参照し、同じ行の末尾のコメントに版を書きます。Renovate (preset) が新しい版の commit へ更新します。

```toml
[vars]
# 同じ Mac で別のアプリの配信が並行しても互いの keychain を消さないよう、アプリごとの名前にする
keychain_name = "<app>.build.keychain"

[tasks.install-keychain]
file = "https://raw.githubusercontent.com/dope-corp/.github/<commit SHA>/ios-signing/install-keychain.sh" # <tag>
env = { KEYCHAIN_NAME = "{{vars.keychain_name}}" }
hide = true

[tasks.remove-keychain]
file = "https://raw.githubusercontent.com/dope-corp/.github/<commit SHA>/ios-signing/remove-keychain.sh" # <tag>
env = { KEYCHAIN_NAME = "{{vars.keychain_name}}" }
hide = true
```

`install-keychain` は、`KEYCHAIN_NAME` のほかに、環境変数 `DIST_CERT_P12` (配布用の証明書と秘密鍵の `.p12` を base64 にしたもの) と `DIST_CERT_PASSWORD` (その `.p12` のパスワード) を受け取ります。検索リストはユーザーで 1 つで、読んで書き戻す処理が並行すると互いの keychain を外すので、両方のタスクは keychain の操作を同じ Mac の dope-corp のアプリの間で `/tmp/dope-corp-keychain-search-list.lock` のロックで直列にします。

## 変更を公開する

`renovate-preset.json`・`.github/workflows/reusable-*.yaml`・`ios-signing/*.sh` のどれかを変えた PR を main に merge したら、手元で次を実行して、次の版の tag と GitHub Release を作ります。tag を作るまで、変更は各リポジトリに届きません。

```sh
mise run release
```

タスクは、手元の clone ではなく dope-corp/.github の main と公開済みの tag から次の版を計算し、前の版からの commit を表示して確認を求めます。確認を待つ間に main や最新の版が変わっていたら、何も作らずに止まります。tag だけがあって GitHub Release が無い版 (前回の Release の作成の失敗) があれば、tag を確かめて Release を作るコマンドを表示して止まります。shallow clone では使えません。版は、前の tag 以降に上のファイルを変えた commit の件名と本文 (squash merge なので PR タイトル) のうち、一番大きい変更で決まります。上のファイルが変わっていなければ tag を作りません。

| commit の件名・本文                                 | 版    |
| --------------------------------------------------- | ----- |
| `<type>!: ...` か、本文に `BREAKING CHANGE:` がある | major |
| `feat: ...`                                         | minor |
| それ以外 (`fix: ...` 等)                            | patch |

入力・secret の削除や改名、必須化のように呼び出し側の変更が要るものは、PR タイトルに `!` を付けて major にします。そのため、このリポジトリは squash merge の commit title を PR タイトルにする設定 (`squash_merge_commit_title: PR_TITLE`) にし、merge の画面で件名を書き換えません。issue・PR の雛形と `SECURITY.md` は版を持たず、main の内容がそのまま各リポジトリに効きます。

tag を CI で作らないのは、`GITHUB_TOKEN` が `workflows` 権限を持てず、workflow ファイルを変えた commit への tag の作成を拒否されることがあるためです。手元の `gh` の認証も、`workflows` 権限が無いとして拒否されたときは `workflow` scope (fine-grained PAT では Workflows の権限) を足します。

各リポジトリでは Renovate が新しい版への更新を、ほかの依存と分けた 1 つの PR にし、minor / patch は CI が通れば自動で merge します (このリポジトリの更新は公開から 7 日待たない)。ほかの依存と分けるのは、mise.toml の remote task の更新が mise のツールの更新と同じ PR に入ると、Renovate が `mise lock` に渡すツール名にその更新も混ぜて失敗するためです。pin・digest の更新は公開日時で猶予を判定できないので、minor / patch とは別の PR (`non-major-review`) にまとめ、人手で merge します。このリポジトリの更新だけは pin・digest も同じ 1 つの PR に入り、入ったときは PR 全体が人手の merge になります。

このリポジトリの workflow は本体を `$/` で呼ぶので、PR の CI が変更後の本体で動きます。

## このリポジトリの開発

ツール・git hook・CI の構成は dope-corp/template を元にしています。セットアップと検査は [dope-corp/template の README](https://github.com/dope-corp/template#readme) を、作成後にテンプレートへ入った変更の取り込みは同じ README の「[template との同期](https://github.com/dope-corp/template#template-との同期)」を参照してください。

## ライセンス

Copyright (C) 2026 Mizuki Sango (msageha)

[AGPL-3.0-only](LICENSE) で公開しています。配布するときは、著作権表示を残し、受け取る人にソースコードを同じライセンスで提供する必要があります。改変版をネットワーク越しに使わせるときも、使う人にソースコードを同じように提供する必要があります。

## タスク

`mise run <task>` で実行します。一覧は `mise.toml` の `[tasks]` から hook が生成します。

<!-- dprint-ignore-start -->
<!-- mise-tasks -->
## `docs`

- **Usage:** `docs`

README.md のタスク一覧を mise.toml から生成し直す

## `pre-commit`

- **Usage:** `pre-commit`

全ファイルに pre-commit の hook を実行する (CI の prek job と同じ検査)

## `release`

- **Usage:** `release`

利用側が版を固定して参照するファイルの変更を merge した後に、main に次の版の tag と GitHub Release を作る
<!-- /mise-tasks -->
<!-- dprint-ignore-end -->
