// Lulu US Trade template measurements, expressed in PDF points (72 points = 1 inch).
// These values come from Lulu's supplied US Trade interior, paperback, hardcover,
// and dust-jacket templates. The finished spine remains page-count dependent.
export const LULU_US_TRADE_TEMPLATE = Object.freeze({
  pointsPerInch: 72,
  trim: Object.freeze({ width: 432, height: 648 }),
  interior: Object.freeze({
    bleed: 9,
    documentWidthWithBleed: 450,
    documentHeightWithBleed: 666,
    safetyMargin: 36
  }),
  paperback: Object.freeze({ bleed: 9 }),
  casewrap: Object.freeze({
    wrap: 45,
    panelWidth: 450,
    panelHeight: 684
  }),
  dustJacket: Object.freeze({
    outerBleed: 18,
    flapSectionWidth: 243,
    panelWidth: 450,
    panelHeight: 666,
    safetyMargin: 36,
    foldSafetyMargin: 18
  })
})
