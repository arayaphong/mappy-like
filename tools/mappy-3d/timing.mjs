// The idle sprite is static. Give the model a natural breath between blinks.
export function mappySteps(sequences) {
  return sequences.map((cells,i)=>i===0 ? 144 : cells.length)
}

// Find the actual cuts between the startled pose, turns, flailing and hold.
export function deathBeats(cells) {
  const spin=cells.indexOf(12)
  const land=cells.indexOf(10,spin)
  const still=cells.lastIndexOf(10)+1
  if(!(spin>0 && land>spin && still>land && cells[still]===11))
    throw new Error('Unexpected Mappy death sequence')
  return {spin,land,still}
}
