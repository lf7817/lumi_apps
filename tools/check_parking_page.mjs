import assert from "node:assert/strict";
import path from "node:path";
import { pathToFileURL } from "node:url";

const pageScript = path.resolve("tools/simulator_web/public/parking/app.js");
let importCounter = 0;

function makeElement(id, initialClasses = []) {
  const classes = new Set(initialClasses);
  return {
    id,
    hidden: false,
    disabled: id === "copyButton",
    href: "#",
    textContent: "",
    attrs: {},
    listeners: {},
    classList: {
      toggle(name, enabled) {
        if (enabled) {
          classes.add(name);
        } else {
          classes.delete(name);
        }
      },
      remove(name) {
        classes.delete(name);
      },
      contains(name) {
        return classes.has(name);
      },
    },
    setAttribute(name, value) {
      this.attrs[name] = String(value);
    },
    removeAttribute(name) {
      delete this.attrs[name];
    },
    addEventListener(type, handler) {
      this.listeners[type] = handler;
    },
  };
}

async function loadPage({ search, userAgent = "Mozilla/5.0" }) {
  const ids = [
    "callLink",
    "copyButton",
    "copyLabel",
    "phoneDisplay",
    "ownerName",
    "plateDisplay",
    "callHint",
    "wechatHint",
    "statusPill",
    "statusText",
    "contactCard",
    "invalidPanel",
  ];
  const elements = Object.fromEntries(ids.map((id) => [id, makeElement(id)]));
  elements.callLink.classList.toggle("is-disabled", true);
  elements.copyLabel.textContent = "复制号码备用";
  elements.wechatHint.hidden = true;
  elements.invalidPanel.hidden = true;
  elements.plateDisplay.hidden = true;

  globalThis.window = {
    location: { search },
    setTimeout() {
      return 0;
    },
  };
  let copiedText = null;
  Object.defineProperty(globalThis, "navigator", {
    configurable: true,
    value: {
      userAgent,
      clipboard: {
        async writeText(value) {
          copiedText = value;
        },
      },
    },
  });
  globalThis.document = {
    title: "",
    getElementById(id) {
      return elements[id];
    },
    createElement() {
      return {
        style: {},
        setAttribute() {},
        select() {},
        remove() {},
      };
    },
    body: {
      appendChild() {},
    },
    execCommand() {
      return true;
    },
  };

  importCounter += 1;
  await import(`${pathToFileURL(pageScript).href}?case=${importCounter}`);
  return { elements, copied: () => copiedText };
}

{
  const { elements, copied } = await loadPage({
    search: "?v=1&p=%2B8613800000001&n=5byg5YWI55Sf",
    userAgent: "Mozilla/5.0 MicroMessenger/8.0.50",
  });
  assert.equal(elements.callLink.href, "tel:+8613800000001");
  assert.equal(elements.callLink.attrs["aria-disabled"], undefined);
  assert.equal(elements.callLink.classList.contains("is-disabled"), false);
  assert.equal(elements.phoneDisplay.textContent, "+861 380000 0001");
  assert.equal(elements.ownerName.textContent, "张先生");
  assert.equal(elements.copyButton.disabled, false);
  assert.equal(elements.wechatHint.hidden, false);
  assert.equal(elements.statusText.textContent, "联系信息已确认");
  assert.equal(elements.statusPill.classList.contains("is-ready"), true);
  assert.equal(globalThis.document.title, "停车联系 · 张先生");
  await elements.copyButton.listeners.click();
  assert.equal(copied(), "+8613800000001");
  assert.equal(elements.copyLabel.textContent, "号码已复制");
}

{
  const { elements } = await loadPage({
    search: "?v=1&p=13800000001",
  });
  assert.equal(elements.callLink.href, "tel:13800000001");
  assert.equal(elements.phoneDisplay.textContent, "138 0000 0001");
  assert.equal(elements.ownerName.textContent, "临时停靠车辆");
  assert.equal(elements.wechatHint.hidden, true);
  assert.equal(elements.plateDisplay.hidden, true);
}

{
  const { elements } = await loadPage({
    search: "?d=BhOAAAAAH___CeW8oOWFiOeUnwgGQTEyMzQ1",
  });
  assert.equal(elements.callLink.href, "tel:13800000001");
  assert.equal(elements.phoneDisplay.textContent, "138 0000 0001");
  assert.equal(elements.ownerName.textContent, "张先生");
  assert.equal(elements.plateDisplay.textContent, "车牌 沪A·12345");
  assert.equal(elements.plateDisplay.hidden, false);
  assert.equal(globalThis.document.title, "停车联系 · 张先生");
}

{
  const { elements } = await loadPage({
    search: "?d=ABOAAAAAH___",
  });
  assert.equal(elements.callLink.href, "tel:13800000001");
  assert.equal(elements.ownerName.textContent, "临时停靠车辆");
  assert.equal(elements.plateDisplay.hidden, true);
}

{
  const { elements } = await loadPage({
    search: "?v=2&p=13800000001",
  });
  assert.equal(elements.contactCard.hidden, true);
  assert.equal(elements.invalidPanel.hidden, false);
  assert.equal(elements.statusText.textContent, "链接信息不完整");
  assert.equal(elements.callLink.href, "#");
}

{
  const tooLong = Buffer.from("九个中文字符用来测试", "utf8").toString("base64url");
  const { elements } = await loadPage({
    search: `?v=1&p=13800000001&n=${tooLong}`,
  });
  assert.equal(elements.contactCard.hidden, true);
  assert.equal(elements.invalidPanel.hidden, false);
}

console.log("parking page checks passed");
