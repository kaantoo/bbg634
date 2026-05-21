"use strict";
const pkcs11js = require("pkcs11js");

const LIB = "/usr/lib/softhsm/libsofthsm2.so";
const p = new pkcs11js.PKCS11();

try {
  p.load(LIB);
  p.C_Initialize();
  console.log("✓ PKCS11 initialize OK");

  const slots = p.C_GetSlotList(true);
  console.log(`✓ Slots (initialized): ${slots.length}`);

  for (const slotId of slots) {
    try {
      const info = p.C_GetTokenInfo(slotId);
      const label = info.label.replace(/\0/g, "").trim();
      console.log(`  Slot ${slotId}: label="${label}"`);
    } catch (e) {
      console.log(`  Slot ${slotId}: ERROR - ${e.message}`);
    }
  }

  p.C_Finalize();
} catch (e) {
  console.error("✗ HATA:", e.message);
}
