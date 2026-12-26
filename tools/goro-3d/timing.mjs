// The two one-frame references have no cycle length. Give the seated idle
// a full breath and the raised sign a short wobble in the model preview.
export function goroSteps(sequences) {
  const ticks=sequences.map(sequence=>sequence.length)
  ticks[0]=144
  ticks[5]=80
  return ticks
}
