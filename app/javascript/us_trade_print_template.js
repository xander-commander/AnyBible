// US Trade production measurements, expressed in PDF points (72 points = 1 inch).
// The finished spine remains page-count dependent.
export const US_TRADE_PRINT_TEMPLATE = Object.freeze({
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
