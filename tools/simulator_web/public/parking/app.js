(() => {
  "use strict";

  const callLink = document.getElementById("callLink");
  const copyButton = document.getElementById("copyButton");
  const copyLabel = document.getElementById("copyLabel");
  const phoneDisplay = document.getElementById("phoneDisplay");
  const ownerName = document.getElementById("ownerName");
  const callHint = document.getElementById("callHint");
  const wechatHint = document.getElementById("wechatHint");
  const statusPill = document.getElementById("statusPill");
  const statusText = document.getElementById("statusText");
  const contactCard = document.getElementById("contactCard");
  const invalidPanel = document.getElementById("invalidPanel");

  const BASE64URL = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";

  function normalizePhone(raw) {
    if (typeof raw !== "string") {
      return null;
    }
    let text = raw.trim();
    if (!text) {
      return null;
    }
    const plus = text.startsWith("+");
    text = text.replace(/[\s\-().]/g, "");
    if (plus) {
      if (!text.startsWith("+")) {
        return null;
      }
      text = text.slice(1);
    }
    if (!/^\d+$/.test(text) || text.length < 7 || text.length > 15) {
      return null;
    }
    return plus ? `+${text}` : text;
  }

  function decodeBase64Url(raw) {
    if (typeof raw !== "string" || raw.length === 0) {
      return "";
    }
    if (!/^[A-Za-z0-9_-]+$/.test(raw) || raw.length % 4 === 1) {
      return null;
    }
    let bits = "";
    for (const character of raw) {
      const value = BASE64URL.indexOf(character);
      if (value < 0) {
        return null;
      }
      bits += value.toString(2).padStart(6, "0");
    }
    const bytes = [];
    for (let index = 0; index + 8 <= bits.length; index += 8) {
      bytes.push(Number.parseInt(bits.slice(index, index + 8), 2));
    }
    try {
      return new TextDecoder("utf-8", { fatal: true }).decode(new Uint8Array(bytes));
    } catch {
      return null;
    }
  }

  function normalizeLabel(raw) {
    if (raw === null || raw === undefined) {
      return "";
    }
    const text = String(raw)
      .trim()
      .replace(/[\u0000-\u001f\u007f]/g, "");
    if (!text) {
      return "";
    }
    const encoder = new TextEncoder();
    if (Array.from(text).length > 8 || encoder.encode(text).length > 24) {
      return null;
    }
    return text;
  }

  function formatPhone(phone) {
    const plus = phone.startsWith("+");
    const digits = plus ? phone.slice(1) : phone;
    let grouped = digits;
    if (digits.length === 11) {
      grouped = `${digits.slice(0, 3)} ${digits.slice(3, 7)} ${digits.slice(7)}`;
    } else if (digits.length > 7) {
      grouped = `${digits.slice(0, 3)} ${digits.slice(3, -4)} ${digits.slice(-4)}`;
    }
    return `${plus ? "+" : ""}${grouped}`;
  }

  function setStatus(kind, text) {
    statusPill.classList.toggle("is-ready", kind === "ready");
    statusPill.classList.toggle("is-error", kind === "error");
    statusText.textContent = text;
  }

  function showInvalid() {
    contactCard.hidden = true;
    invalidPanel.hidden = false;
    setStatus("error", "链接信息不完整");
    document.title = "停车联系 · 信息不完整";
  }

  async function copyPhone(phone) {
    try {
      await navigator.clipboard.writeText(phone);
      return true;
    } catch {
      const textarea = document.createElement("textarea");
      textarea.value = phone;
      textarea.setAttribute("readonly", "");
      textarea.className = "copy-fallback";
      document.body.appendChild(textarea);
      textarea.select();
      let copied = false;
      try {
        copied = document.execCommand("copy");
      } catch {
        copied = false;
      }
      textarea.remove();
      return copied;
    }
  }

  const params = new URLSearchParams(window.location.search);
  const version = params.get("v");
  const phone = version && version !== "1" ? null : normalizePhone(params.get("p"));
  const decodedLabel = decodeBase64Url(params.get("n"));
  const label = normalizeLabel(decodedLabel);

  if (!phone || label === null) {
    showInvalid();
    return;
  }

  const effectiveLabel = label || "临时停靠车辆";
  callLink.href = `tel:${phone}`;
  callLink.classList.remove("is-disabled");
  callLink.removeAttribute("aria-disabled");
  callLink.setAttribute("aria-label", `拨打车主电话 ${formatPhone(phone)}`);
  phoneDisplay.textContent = formatPhone(phone);
  ownerName.textContent = effectiveLabel;
  copyButton.disabled = false;
  callHint.textContent = "点击后由系统拨号确认";
  setStatus("ready", "联系信息已确认");
  document.title = label ? `停车联系 · ${label}` : "停车联系";

  const isWechat = /MicroMessenger/i.test(navigator.userAgent);
  if (isWechat) {
    wechatHint.hidden = false;
  }

  copyButton.addEventListener("click", async () => {
    const copied = await copyPhone(phone);
    copyLabel.textContent = copied ? "号码已复制" : "复制失败，请长按号码";
    window.setTimeout(() => {
      copyLabel.textContent = "复制号码备用";
    }, 1800);
  });
})();
