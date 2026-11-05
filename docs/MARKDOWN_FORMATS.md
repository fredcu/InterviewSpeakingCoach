# 导入文件格式（JD、简历、题库）

三类文件都用 UTF-8 的 `.md`。App 读入时会去掉开头的 BOM，并把换行统一成 `\n`。

## JD.md

- 普通 Markdown，结构随意，App 不解析，原样发给模型。
- 不超过 9000 字符（英文约 1300 词）。超出的部分不会发给模型，导入时会提示。
- 职位名称要在 App 的「职位名称」里另外填，不会从 JD 里读取。

## Resume.md

- 普通 Markdown，不超过 9000 字符，规则和 JD 一样。
- 只写实际提交过的简历内容。示范回答和评分只会用这里的事实，写进去的内容都会被当成真的。

## QuestionBank.md

```markdown
# Interview Question Bank

## Tell me about yourself.

I have worked in inventory planning for ...

## Describe a time you handled a supplier delay.

Last year, one of our key suppliers ...
```

- 每道题单独占一行，以 `## ` 开头（两个井号加一个空格，在行首）。
- 第一个 `## ` 之前的内容（如 `# 标题`）会被忽略；`###` 等更深的标题不算新题。
- 示范回答写成纯文本段落：不用列表、加粗，答案里也不要有以 `## ` 开头的行。App 按纯文本显示。
- 示范回答写成说出来的自然英语，120–180 词，只用简历里有的事实。
- 导入时可选「合并」（同名问题更新示范，新题追加）或「替换全部」。App 也能导出同样格式的 `QuestionBank.md`。
