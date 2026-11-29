# 简繁搜索词典数据

本目录只存放由 OpenCC 词典生成的关键词搜索映射，运行时由
`server/src/infrastructure/search/search-dictionary.ts` 解析。

## 数据来源

- 上游包：`opencc-js@1.4.2`
- 上游数据：`opencc-data`（<https://github.com/nk2028/opencc-data>）
- 许可：Apache License 2.0，见同目录 `LICENSE-OPENCC.txt`
- 生成文件：
  - `opencc-ts-characters.generated.ts`：繁体 -> 简体字符，3,512 条
  - `opencc-st-characters.generated.ts`：简体 -> 繁体默认字符，3,881 条
  - `opencc-ts-phrases.generated.ts`：繁体 -> 简体短语例外，477 条

生成物只保留词典字符串，不含上游代码。修改或再分发时需保留本说明与
`LICENSE-OPENCC.txt`。

## 再生成

```bash
npm pack opencc-js@1.4.2 --pack-destination /tmp
tar -xzf /tmp/opencc-js-1.4.2.tgz -C /tmp
node scripts/generate-search-dictionary.mjs --source /tmp/package
```

脚本会同时生成：

- 本目录下三个 server 数据文件；
- `web/apps/qsmds-arco/src/utils/search-dictionary.generated.ts`。

两份生成物必须保持一致，由根目录 `scripts/search-dictionary-parity.test.mjs`
校验 `OPENCC_DATA_SHA256`、条数与文件头。不要手工编辑任何
`*.generated.ts`。

## 当前校验值

- 数据 SHA-256：`ad484dcaa42e41f189d37d837bb64ec7e36451a5ba49f77707d2a32b5114fffa`
- TSCharacters：3,512
- STCharacters：3,881
- TSPhrases：477
