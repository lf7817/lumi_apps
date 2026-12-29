(() => {
  "use strict";

  const callLink = document.getElementById("callLink");
  const copyButton = document.getElementById("copyButton");
  const copyLabel = document.getElementById("copyLabel");
  const phoneDisplay = document.getElementById("phoneDisplay");
  const ownerName = document.getElementById("ownerName");
  const plateDisplay = document.getElementById("plateDisplay");
  const callHint = document.getElementById("callHint");
  const wechatHint = document.getElementById("wechatHint");
  const statusPill = document.getElementById("statusPill");
  const statusText = document.getElementById("statusText");
  const contactCard = document.getElementById("contactCard");
  const invalidPanel = document.getElementById("invalidPanel");

  const BASE64URL = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
  const PROVINCES = [
    "京", "津", "冀", "晋", "蒙", "辽", "吉", "黑", "沪", "苏", "浙",
    "皖", "闽", "赣", "鲁", "豫", "鄂", "湘", "粤", "桂", "琼", "渝",
    "川", "贵", "云", "藏", "陕", "甘", "青", "宁", "新",
  ];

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

  function decodeBase64UrlBytes(raw) {
    if (typeof raw !== "string" || raw.length === 0) {
      return new Uint8Array();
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
    return new Uint8Array(bytes);
  }

  function decodeUtf8(bytes) {
    try {
      return new TextDecoder("utf-8", { fatal: true }).decode(bytes);
    } catch {
      return null;
    }
  }

  function decodeBase64Url(raw) {
    const bytes = decodeBase64UrlBytes(raw);
    return bytes === null ? null : decodeUtf8(bytes);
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

  function normalizePlate(raw) {
    if (typeof raw !== "string") {
      return null;
    }
    const text = raw.trim();
    if (!text) {
      return "";
    }
    const province = text.slice(0, 1);
    if (!PROVINCES.includes(province)) {
      return null;
    }
    const remainder = text
      .slice(1)
      .toUpperCase()
      .replace(/[\s\-·•]/g, "");
    if (!/^[A-Z][A-Z0-9]{4,6}$/.test(remainder)) {
      return null;
    }
    return `${province}${remainder}`;
  }

  function decodeCompactPayload(raw) {
    const bytes = decodeBase64UrlBytes(raw);
    if (!bytes || bytes.length < 9) {
      return null;
    }
    let position = 0;
    const flags = bytes[position];
    position += 1;
    if ((flags & ~7) !== 0) {
      return null;
    }
    const plus = (flags & 1) !== 0;
    const hasLabel = (flags & 2) !== 0;
    const hasPlate = (flags & 4) !== 0;

    const nibbleAt = (index) =>
      index % 2 === 0 ? bytes[position + Math.floor(index / 2)] >> 4 : bytes[position + Math.floor(index / 2)] & 15;
    let digits = "";
    let nibbleIndex = 0;
    while (nibbleIndex < 15) {
      const nibble = nibbleAt(nibbleIndex);
      if (nibble === 15) {
        break;
      }
      if (nibble > 9) {
        return null;
      }
      digits += String(nibble);
      nibbleIndex += 1;
    }
    while (nibbleIndex < 16) {
      if (nibbleAt(nibbleIndex) !== 15) {
        return null;
      }
      nibbleIndex += 1;
    }
    position += 8;
    const phone = normalizePhone(`${plus ? "+" : ""}${digits}`);
    if (!phone) {
      return null;
    }

    let label = "";
    if (hasLabel) {
      if (position >= bytes.length) {
        return null;
      }
      const length = bytes[position];
      position += 1;
      if (length < 1 || length > 24 || position + length > bytes.length) {
        return null;
      }
      const text = decodeUtf8(bytes.slice(position, position + length));
      position += length;
      label = normalizeLabel(text);
      if (!label) {
        return null;
      }
    }

    let plate = "";
    if (hasPlate) {
      if (position + 2 > bytes.length) {
        return null;
      }
      const provinceIndex = bytes[position];
      const length = bytes[position + 1];
      position += 2;
      if (
        provinceIndex >= PROVINCES.length ||
        length < 5 ||
        length > 7 ||
        position + length > bytes.length
      ) {
        return null;
      }
      const remainder = decodeUtf8(bytes.slice(position, position + length));
      position += length;
      plate = normalizePlate(`${PROVINCES[provinceIndex]}${remainder ?? ""}`);
      if (!plate) {
        return null;
      }
    }

    if (position !== bytes.length) {
      return null;
    }
    return { phone, label, plate };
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

  function formatPlate(plate) {
    if (plate.length < 2) {
      return plate;
    }
    return `${plate.slice(0, 2)}·${plate.slice(2)}`;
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
  let contact = null;
  const compact = params.get("d");
  if (compact !== null) {
    contact = decodeCompactPayload(compact);
  } else {
    const version = params.get("v");
    const legacyPhone = version && version !== "1" ? null : normalizePhone(params.get("p"));
    const decodedLabel = decodeBase64Url(params.get("n"));
    const legacyLabel = normalizeLabel(decodedLabel);
    if (legacyPhone && legacyLabel !== null) {
      contact = { phone: legacyPhone, label: legacyLabel, plate: "" };
    }
  }

  if (!contact) {
    showInvalid();
    return;
  }

  const { phone, label, plate } = contact;
  const effectiveLabel = label || "临时停靠车辆";
  callLink.href = `tel:${phone}`;
  callLink.classList.remove("is-disabled");
  callLink.removeAttribute("aria-disabled");
  callLink.setAttribute("aria-label", `拨打车主电话 ${formatPhone(phone)}`);
  phoneDisplay.textContent = formatPhone(phone);
  ownerName.textContent = effectiveLabel;
  if (plate) {
    plateDisplay.textContent = `车牌 ${formatPlate(plate)}`;
    plateDisplay.hidden = false;
  }
  copyButton.disabled = false;
  callHint.textContent = "点击后由系统拨号确认";
  setStatus("ready", "联系信息已确认");
  document.title = label
    ? `停车联系 · ${label}`
    : plate
      ? `停车联系 · ${formatPlate(plate)}`
      : "停车联系";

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
