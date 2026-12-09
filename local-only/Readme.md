# opencode (local-only) for Windows x64

## Contents

| File | Purpose |
| --- | --- |
| `opencode.exe` | opencode, built from `github.com/Matthias-Gerhards/opencode_local` |
| `rg.exe` | ripgrep 15.1.0 (file search, required by opencode; `install.bat` copies it to where opencode looks for it) |
| `install.bat` | Creates `opencode.jsonc` from the template with your organisation name, model name and server URL, copies `rg.exe` and optionally stores the API key |
| `opencode.jsonc_template` | Configuration template (never changed by `install.bat`) |

## Setup

1. Copy this folder to a permanent location, e.g. `C:\Tools\opencode-windows\`.
2. Run `install.bat` in this folder and enter, one after the other:
   - `Organisations_Name`: display name of the provider, e.g. `ACME LLM`
   - `Model_Name`: the model ID as returned by `GET <baseURL>/models`, e.g. `qwen3-coder:30b` (also used as the model's
     display name)
   - `Model_Url`: address of your organisation's LLM server, e.g. `http://llm.intern:8000/v1`
   - `Windows_Username`: the Windows user who will run opencode (press Enter for the current user)
   - `ORGANISATION_API_KEY`: the API key of your LLM server. Press Enter if the server needs no key, or to keep a key
     stored by an earlier run. The key is visible while you type it

   `install.bat` creates `opencode.jsonc` from `opencode.jsonc_template` in this folder and copies it to
   `C:\Users\<Windows_Username>\.config\opencode\opencode.jsonc`. The folder `.config\opencode` is created if
   needed; the user folder `C:\Users\<Windows_Username>` must already exist, otherwise `install.bat` stops with an
   error and changes nothing. In both places, an existing `opencode.jsonc` is saved as `opencode.jsonc.bak` first
   (replacing the backup of the previous run). It also copies `rg.exe` to
   `C:\Users\<Windows_Username>\.cache\opencode\bin\rg.exe`, where opencode finds it without any `PATH` entry.
   You can run `install.bat` again to correct a value; manual edits to `opencode.jsonc` are then only kept in
   `opencode.jsonc.bak`. If `"context"` / `"output"` do not match the model, adjust them in
   `C:\Users\<Windows_Username>\.config\opencode\opencode.jsonc`.

   To edit it by hand instead, copy `opencode.jsonc_template` to `%USERPROFILE%\.config\opencode\opencode.jsonc`
   and fill in the `"organisation"` section:
   - `"baseURL"`: address of your organisation's LLM server, e.g. `http://llm.intern:8000/v1`
   - the model ID instead of `"model-id"` (as returned by `GET <baseURL>/models`)
   - `"context"` / `"output"` to match the model

   At the very top, set `"model"` to the same model ID: `"organisation/<model-id>"`.

   The provider name `organisation` can be changed, but it must be identical in all five places marked
   `[organisation]` in `opencode.jsonc` (the provider key, `"model"` and three entries under `"policies"`).
3. If you entered an API key: `install.bat` stores it as the user environment variable `ORGANISATION_API_KEY`
   (the name under `"env"` in `opencode.jsonc`). This only works for the logged-in user, so run `install.bat` as the
   Windows user who will run opencode. The key takes effect in newly opened terminals. If opencode already ran, stop
   its background server once: `opencode.exe service stop`. To change the key later, run `install.bat` again, or
   use `setx ORGANISATION_API_KEY "<key>"`. If you rename the variable under `"env"`, set it yourself with `setx`.
4. Start `opencode.exe` in the project folder, with its full path or after adding `C:\Tools\opencode-windows` to
   your `PATH`:

   ```bat
   C:\Tools\opencode-windows\opencode.exe
   ```

   No start script is needed: the offline settings are built into the program or come from `opencode.jsonc`.

## Check

```bat
opencode.exe models
```

The output must list `organisation/<model-id>`.

## Troubleshooting

- **The model does not read files / does not call tools:** the server must support tool calling. For reasoning
  models, select a lower reasoning variant in opencode (`none` where the model offers it), or set `"body": { "reasoning_effort": "none" }` on the
  model in `opencode.jsonc`.
- **Mistral Large 4, Mistral Small 4, gpt-oss-120b:** `opencode.jsonc` contains commented-out example entries for
  these models. Uncomment only the ones your server offers, replace each placeholder key such as
  `"<mistral-large-4-id>"` (not replaced by the install script) with the ID from `GET <baseURL>/models`, and set
  `"limit.context"` (preset: 128000) to the server's context length if the server is started with a smaller
  `--max-model-len`. The vLLM flags each model needs for tool calls are noted next to its entry.
- **"Timed out waiting for response headers":** add e.g. `"headerTimeout": 900000` (milliseconds) under
  `"settings"`.
- **"ripgrep not found":** run `install.bat` again, or copy `rg.exe` to
  `C:\Users\<Windows_Username>\.cache\opencode\bin\rg.exe` by hand.
- **"ECONNREFUSED", or a different model is used:** set `"model": "organisation/<model-id>"` in
  `opencode.jsonc`.
- **The provider is missing from `opencode.exe models` after renaming it:** the name in one of the five
  `[organisation]` places in `opencode.jsonc` does not match. The policies block every provider that is not allowed
  by name, without an error message.
- **Web search, updates and the free opencode cloud models:** disabled in the program itself; they cannot be
  turned on.
- **API key or other changes are ignored:** on first launch opencode starts a background server that keeps running
  after you close opencode and is reused on every start. It keeps the environment variables it was started with.
  Fix:

  ```bat
  opencode.exe service stop
  ```

  Then start opencode again as usual.

## Updating to a new version

1. Close opencode and stop the background server:

   ```bat
   opencode.exe service stop
   ```

2. Replace `opencode.exe` with the new file.
3. Compare the new `opencode.jsonc_template` with your own `opencode.jsonc` and copy over new entries (e.g. `"model"`). Do not simply
   overwrite your own file, otherwise `baseURL` and the model ID are placeholders again.

### Updating from a release with `opencode-offline.cmd`

Older releases were started through `opencode-offline.cmd`, which no longer exists. After step 2, either run
`install.bat` once more (your `opencode.jsonc` is then saved as `opencode.jsonc.bak`; copy your own changes back), or
do its two remaining jobs by hand:

1. Copy `rg.exe` to `%USERPROFILE%\.cache\opencode\bin\rg.exe`.
2. If your server needs an API key: `setx ORGANISATION_API_KEY "<key>"`, then open a new terminal.

Delete the old `opencode-offline.cmd` and start `opencode.exe` directly from then on.

### Updating from a release up to 2026-11-10

Releases up to 2026-11-10 stored sessions in `opencode-local-tree-sitter.db`; newer releases use
`opencode-local-only.db`. Without the following step, opencode starts with an empty session list (the old sessions
are not deleted). To keep them, do this after step 1 and before the first start of the new version:

1. Show the database path of the new version:

   ```bat
   opencode.exe debug paths
   ```

   The `db` line ends in `opencode-local-only.db`.
2. In that folder, rename `opencode-local-tree-sitter.db` to `opencode-local-only.db`. If files ending in
   `-wal` or `-shm` exist next to it, rename them the same way (`opencode-local-only.db-wal`,
   `opencode-local-only.db-shm`).
