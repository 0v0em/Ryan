# Ryan 工作区工具 Harness

通过 Ryan 已有的本地 MCP 接口，模型可以编写一个 Python 函数、提供输入输出样例、运行测试，以及在测试通过后把工具保存在所选工作区。后续对话可以列出和调用已保存的工具。每个工具有独立名称，更新版本时使用新名称。

## 在 Ryan 中连接

1. 为这类任务准备独立工作区。在该工作区的执行环境安装 Python 3.8 或更新版本，并把 server.py 复制进去。安卓和 iOS 上使用工作区内能访问的路径。
2. 打开 **设置 → MCP**，新增 **stdio** 服务并绑定该工作区。也可导入下面的 JSON，把路径替换为当前执行环境中可用的绝对路径。
3. 在该工作区的普通对话中启用此 MCP 服务。需要允许模型自动运行工作区工具时，在该对话的工具设置里选 **完全访问**。移动端的操作范围由现有沙箱和授权目录决定，桌面端由运行该服务的账户与工作区决定。

~~~json
{
  "mcpServers": {
    "Ryan Workspace Tool Harness": {
      "type": "stdio",
      "command": "python3",
      "args": [
        "/path/to/server.py",
        "--root",
        "/path/to/private-workspace/tools",
        "--allow-authoring"
      ]
    }
  }
}
~~~

开启 --allow-authoring 允许模型编写并执行 Python。收到的代码和已保存的工具会用当前工作区执行环境的权限运行。请在专门授权的工作区启用，按需要授予目录权限。移除 --allow-authoring 后，服务只提供列出和运行已保存工具的接口。

## 让模型做一个工具

在对话里发送以下请求。

> 用 Ryan 的工具 Harness 写一个 count_chars 工具，输入是含 text 的 JSON 对象，返回 count。用 Ryan → 4 和 你好 → 2 两个用例测试，测试通过后保存。最后调用工具统计“应用助手”。

Harness 暴露的三个入口如下。

| 入口 | 行为 |
| --- | --- |
| ryan_create_tool | 接收工具名称、说明、含 main(arguments) 的 Python 源码和样例。逐个运行样例，全部通过后发布。 |
| ryan_list_created_tools | 列出工作区中已发布的工具与说明。 |
| ryan_run_created_tool | 按名称运行工具并返回 JSON 结果。 |

每个工具用独立的 Python 进程运行。函数参数是 JSON 对象，返回值是合法 JSON。进程的单次调用上限为三秒。执行环境本身负责隔离进程和本机资源。

## 应用助手浮窗

Ryan 目前的应用助手浮窗使用自己的预定义操作协议。这个 Harness 接到普通对话已有的工作区 MCP 入口。若要从浮窗里直接创建和调用工具，需要让浮窗复用该入口，并将权限绑定到明确的对话与工作区。

## 测试

~~~bash
python3 -m unittest discover -s tool/app_assistant_harness -v
~~~
