import { ApiException } from '../infrastructure/http/api.exception'
import type {
  MpIdentityAdminRecord,
  MpIdentityListOptions,
} from '../modules/mp-auth/mp-identity-admin.service'

interface Dependencies {
  run(options: MpIdentityListOptions): Promise<MpIdentityAdminRecord[]>
  output: { log(value: string): void, error(value: string): void }
  processRef: { exitCode?: number | string | null }
}

const INVALID_ARGUMENTS_MESSAGE = 'Invalid mp identity list arguments'

export function parseMpIdentityListArguments(
  argv: readonly string[],
): MpIdentityListOptions {
  let username: string | undefined
  let openid: string | undefined
  const seen = new Set<string>()

  for (let index = 0; index < argv.length; index += 1) {
    const key = argv[index]
    if (seen.has(key)) {
      throw new Error(INVALID_ARGUMENTS_MESSAGE)
    }
    seen.add(key)

    if (key !== '--username' && key !== '--openid') {
      throw new Error(INVALID_ARGUMENTS_MESSAGE)
    }

    const value = argv[++index]
    if (typeof value !== 'string' || value.trim().length === 0) {
      throw new Error(INVALID_ARGUMENTS_MESSAGE)
    }
    if (key === '--username') {
      username = value.trim()
    }
    else {
      openid = value.trim()
    }
  }

  if ((username === undefined) === (openid === undefined)) {
    throw new Error(INVALID_ARGUMENTS_MESSAGE)
  }

  return { username, openid }
}

async function runDefault(
  options: MpIdentityListOptions,
): Promise<MpIdentityAdminRecord[]> {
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
    return await application.get(MpIdentityAdminService).list(options)
  }
  finally {
    await application.close()
  }
}

/** 只读查询：按用户名或完整 openid 列出绑定，输出脱敏 openid。 */
export async function runMpIdentityListCli(
  argv: readonly string[],
  dependencies: Dependencies = {
    run: runDefault,
    output: console,
    processRef: process,
  },
): Promise<void> {
  try {
    const options = parseMpIdentityListArguments(argv)
    const bindings = await dependencies.run(options)
    dependencies.output.log(JSON.stringify({
      kind: 'mp_identity_list',
      bindings,
    }))
  }
  catch (error) {
    dependencies.output.error(JSON.stringify({
      kind: 'mp_identity_list',
      status: 'failed',
      code: error instanceof ApiException
        ? error.code
        : 'MP_IDENTITY_CLI_FAILED',
    }))
    dependencies.processRef.exitCode = 1
  }
}

if (require.main === module) {
  void runMpIdentityListCli(process.argv.slice(2))
}
