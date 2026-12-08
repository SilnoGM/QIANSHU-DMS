import antfu from '@antfu/eslint-config'
import vueI18n from '@intlify/eslint-plugin-vue-i18n'

export default antfu(
  {
    vue: true,
    unocss: true,
    markdown: false,
    ignores: [
      '**/public',
      '**/dist*',
      'apps/qsmds-arco/src/api/generated/**',
      // OpenCC 生成数据是单行词典字符串，格式由生成脚本决定；不参与手写源码风格检查。
      'apps/qsmds-arco/src/utils/search-dictionary.generated.ts',
      // Mimosa 插件会把会话 hook 状态写进当前工作目录下的 .mimosa，它不是项目源码；
      // 未忽略时 apps/qsmds-arco 下会出现大量 jsonc 格式错误并让 lint 整体失败。
      // 忽略口径与根 .gitignore 的 .mimosa/ 保持一致。
      '**/.mimosa/**',
    ],
  },
  {
    rules: {
      'e18e/prefer-static-regex': 'off',
      'eslint-comments/no-unlimited-disable': 'off',
      'curly': ['error', 'all'],
      'ts/no-unused-expressions': ['error', {
        allowShortCircuit: true,
        allowTernary: true,
      }],
    },
  },
  {
    files: [
      'apps/qsmds-arco/**/*.vue',
      'examples/*/**/*.vue',
      'packages/**/*.vue',
    ],
    rules: {
      'vue/block-order': ['error', {
        order: ['i18n', 'script', 'template', 'style'],
      }],
    },
  },
  {
    // ECharts 只允许在 QsChart/echarts.ts 中按需注册；其他文件只能 import type，
    // 防止后续误写全量 import 把整包打进页面 chunk。
    files: ['apps/qsmds-arco/src/**/*.{ts,vue}'],
    ignores: ['apps/qsmds-arco/src/components/business/QsChart/echarts.ts'],
    rules: {
      'ts/no-restricted-imports': ['error', {
        paths: [{
          name: 'echarts',
          message: 'ECharts 运行时入口只允许在 QsChart/echarts.ts 中按需注册。',
          allowTypeImports: true,
        }],
        patterns: [{
          group: ['echarts/*'],
          message: 'ECharts 子入口只允许在 QsChart/echarts.ts 中使用。',
          allowTypeImports: true,
        }],
      }],
    },
  },
  {
    files: [
      'pnpm-workspace.yaml',
    ],
    rules: {
      'pnpm/yaml-enforce-settings': 'off',
    },
  },
  ...vueI18n.configs['flat/recommended'],
  {
    rules: {
      '@intlify/vue-i18n/no-raw-text': 'off',
    },
    settings: {
      'vue-i18n': {
        localeDir: [
          'packages/locales/lang/**/*.{json,json5,yaml,yml}',
          'apps/*/src/locales/lang/**/*.{json,json5,yaml,yml}',
          'examples/*/src/locales/lang/**/*.{json,json5,yaml,yml}',
        ],
        messageSyntaxVersion: '^11.0.0',
      },
    },
  },
)
