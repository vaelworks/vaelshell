"use strict";

const vscode = require("vscode");
const { LanguageClient, TransportKind } = require("vscode-languageclient/node");

/** @type {LanguageClient | undefined} */
let client;

/**
 * Activates the VaelShell extension and starts `vsh lsp` when enabled.
 * @param {vscode.ExtensionContext} context
 */
async function activate(context) {
  const cfg = vscode.workspace.getConfiguration("vaelshell");
  const enabled = cfg.get("lsp.enable", true);
  if (!enabled) {
    return;
  }

  const command = cfg.get("lsp.path", "vsh");
  const args = cfg.get("lsp.args", ["lsp"]);

  const serverOptions = {
    command,
    args,
    transport: TransportKind.stdio,
  };

  const clientOptions = {
    documentSelector: [{ scheme: "file", language: "vaelshell" }],
    synchronize: {
      fileEvents: vscode.workspace.createFileSystemWatcher("**/*.{vsh,vshm}"),
    },
  };

  client = new LanguageClient(
    "vaelshell-lsp",
    "VaelShell Language Server",
    serverOptions,
    clientOptions
  );

  try {
    await client.start();
    context.subscriptions.push(client);
  } catch (err) {
    const detail = err && err.message ? err.message : String(err);
    vscode.window.showWarningMessage(
      `VaelShell LSP failed to start ('${command}'): ${detail}. Ensure 'vsh' is on your PATH or configure 'vaelshell.lsp.path'.`
    );
    client = undefined;
  }
}

/**
 * Deactivates the extension and stops the language server cleanly.
 */
async function deactivate() {
  if (client) {
    const activeClient = client;
    client = undefined;
    await activeClient.stop();
  }
}

module.exports = {
  activate,
  deactivate,
};
