import { ApiException } from '../infrastructure/http/api.exception'
import type {
  MpIdentityResetOptions,
  MpIdentityResetResult,
} from '../modules/mp-auth/mp-identity-admin.service'

interface Dependencies {
  run(options: MpIdentityResetOptions): Promise<MpIdentityResetResult>
  output: { log(value: string): void, error(value: string): void }
  processRef: { exitCode?: number | string | null }
}

const INVALID_ARGUMENTS_MESSAGE = 'Invalid mp identity reset arguments'
const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/iu

export function parseMpIdentityResetArguments(
  argv: readonly string[],
): MpIdentityResetOptions {
  let bindingId: string | undefined
  let username: string | undefined
  let openid: string | undefined
  let all = false
  let apply = false
  let modeSeen = false
  const seen = new Set<string>()

  for (let index = 0; index < argv.length; index += 1) {
    const key = argv[index]
    if (seen.has(key)) {
      throw new Error(INVALID_ARGUMENTS_MESSAGE)
    }
    seen.add(key)

    if (key === '--all') {
      all = true
      continue
    }
    if (key === '--apply' || key === '--dry-run') {
      if (modeSeen) {
        throw new Error(INVALID_ARGUMENTS_MESSAGE)
      }
      modeSeen = true
      apply = key === '--apply'
      continue
    }
    if (
      key !== '--binding-id'
      && key !== '--username'
      && key !== '--openid'
    ) {
      throw new Error(INVALID_ARGUMENTS_MESSAGE)
    }

    const value = argv[++index]
    if (typeof value !== 'string' || value.trim().length === 0) {
      throw new Error(INVALID_ARGUMENTS_MESSAGE)
    }
    if (key === '--binding-id') {
      bindingId = value.trim()
    }
    else if (key === '--username') {
      username = value.trim()
    }
    else {
      openid = value.trim()
    }
  }

  const targetCount = [bindingId, username, openid].filter(
    value => value !== undefined,
  ).length
  if (targetCount !== 1) {
    throw new Error(INVALID_ARGUMENTS_MESSAGE)
  }
  if (all && username === undefined) {
    throw new Error(INVALID_ARGUMENTS_MESSAGE)
  }
  if (username !== undefined && !all) {
    throw new Error(INVALID_ARGUMENTS_MESSAGE)
  }
  if (bindingId !== undefined && !UUID_PATTERN.test(bindingId)) {
    throw new Error(INVALID_ARGUMENTS_MESSAGE)
  }

  return { bindingId, username, openid, apply }
}

async function runDefault(
  options: MpIdentityResetOptions,
): Promise<MpIdentityResetResult> {
  const [
    { NestFactory },
    { MpIdentityModule },
    { MpIdentityAdminService },
  ] = await Promise.all([
    import('@nestjs/core'),
    import('./mp-identity.module'),
    import('../modules/mp-auth/mp-identity-admin.service'),
  ])
  const application = await NestFactory.createApplicationContext(
    MpIdentityModule,
    { abortOnError: false, logger: false },
  )
  try {
    return await application.get(MpIdentityAdminService).reset(options)
  }
  finally {
    await application.close()
  }
}

/** 默认预览；执行必须显式 --apply；--all 只能与 --username 一起使用。 */
export async function runMpIdentityResetCli(
  argv: readonly string[],
  dependencies: Dependencies = {
    run: runDefault,
    output: console,
    processRef: process,
  },
): Promise<void> {
  try {
    const options = parseMpIdentityResetArguments(argv)
    const result = await dependencies.run(options)
    dependencies.output.log(JSON.stringify({
      kind: 'mp_identity_reset',
      mode: options.apply ? 'applied' : 'preview',
      ...result,
    }))
  }
  catch (error) {
    dependencies.output.error(JSON.stringify({
      kind: 'mp_identity_reset',
      status: 'failed',
      code: error instanceof ApiException
        ? error.code
        : 'MP_IDENTITY_CLI_FAILED',
    }))
    dependencies.processRef.exitCode = 1
  }
}

if (require.main === module) {
  void runMpIdentityResetCli(process.argv.slice(2))
}
