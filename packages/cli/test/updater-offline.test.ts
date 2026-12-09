// local-only: the CLI is wired to Updater.offlineLayer, so no update check or upgrade reaches the network.
import { NodeServices } from "@effect/platform-node"
import { EffectFlock } from "@opencode/util/effect-flock"
import { LayerNode } from "@opencode/util/effect/layer-node"
import { Global } from "@opencode/util/global"
import { AppProcess } from "@opencode/util/process"
import { expect } from "bun:test"
import { Effect, FileSystem, Layer, Stream } from "effect"
import { ChildProcessSpawner } from "effect/process"
import path from "node:path"
import { Updater } from "../src/services/updater"
import { testEffect } from "../../core/test/lib/effect"

const it = testEffect(NodeServices.layer)

const offline = Effect.gen(function* () {
  const fs = yield* FileSystem.FileSystem
  const root = yield* fs.makeTempDirectoryScoped({ prefix: "opencode-updater-offline-" })
  const global = Global.make({
    home: path.join(root, "home"),
    data: path.join(root, "data"),
    cache: path.join(root, "cache"),
    config: path.join(root, "config"),
    state: path.join(root, "state"),
    tmp: path.join(root, "tmp"),
    bin: path.join(root, "bin"),
    log: path.join(root, "log"),
    repos: path.join(root, "repos"),
  })
  // The config allows automatic updates: the offline layer must ignore it.
  yield* fs.makeDirectory(global.config, { recursive: true })
  yield* fs.writeFileString(path.join(global.config, "opencode.json"), JSON.stringify({ update: "auto" }))
  const spawner = yield* ChildProcessSpawner.ChildProcessSpawner
  return yield* Updater.Service.pipe(
    Effect.provide(Updater.offlineLayer),
    Effect.provide(
      LayerNode.compile(EffectFlock.node, {
        replacements: [Global.node.replace(Layer.succeed(Global.Service, global))],
      }),
    ),
    Effect.provideService(Global.Service, global),
    Effect.provideService(
      AppProcess.Service,
      AppProcess.Service.of({
        ...spawner,
        run: () => Effect.die("Unexpected command"),
        runStream: () => Stream.die("Unexpected streaming command"),
      }),
    ),
  )
})

it.live("skips the automatic update check even when the config allows updates", () =>
  Effect.gen(function* () {
    const updater = yield* offline
    expect(yield* updater.run()).toBeUndefined()
  }),
)

it.live("reports manual update checks as unavailable", () =>
  Effect.gen(function* () {
    const updater = yield* offline
    expect(yield* updater.check()).toEqual({
      type: "unavailable",
      message: "Updates are disabled in this offline build. Replace opencode by hand to update.",
    })
  }),
)

it.live("fails version lookups, upgrades and applies without running an installer", () =>
  Effect.gen(function* () {
    const updater = yield* offline
    const errors = yield* Effect.all([
      updater.latest("npm").pipe(Effect.flip),
      updater.upgrade("npm", "9.9.9").pipe(Effect.flip),
      updater.apply("9.9.9").pipe(Effect.flip),
    ])
    for (const error of errors) expect(error.message).toContain("Updates are disabled in this offline build")
  }),
)
