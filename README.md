# 古墓疾行账号服务

该服务与光影账号服务使用相同的 ASP.NET Core 8、MongoDB Atlas、JWT、
BCrypt 和网页管理后台方案，但使用独立配置，不写入光影的数据。

- 数据库：`GuMu`
- 集合：`users`
- JWT Issuer：`GuMu.Api`
- JWT Audience：`GuMu.Unity`
- 角色：`player`、`vip`、`admin`

## 本地启动

复制 `GuMu.Api/local.settings.example.json` 为
`GuMu.Api/local.settings.json`，填写独立的 MongoDB 连接串和 JWT 密钥。
初始化账号通过 `Bootstrap` 配置创建。

示例初始账号：

```text
管理员：gumu_admin / GumuAdmin123
高级账户：gumu_vip / GumuVip123
```

```powershell
cd Server/GuMu.Api
dotnet run --urls http://127.0.0.1:5080
```

管理后台：

```text
http://127.0.0.1:5080
```

## 公网部署

仓库根目录的 `render.yaml` 会创建独立的 `gumu-api` Web 服务。
部署时必须填写：

```text
MONGO_CONNECTION_STRING
Bootstrap__AdminUsername
Bootstrap__AdminPassword
Bootstrap__VipUsername
Bootstrap__VipPassword
```

`JWT_KEY` 由 Render 自动生成。MongoDB 数据库名固定为 `GuMu`，
不会写入光影使用的 `GuangYingTongTu` 数据库。

部署完成后，将公网地址写入 Unity 的
`Assets/Resources/AuthApiSettings.asset`，或通过
`GUMU_AUTH_API_URL` 环境变量覆盖。
