// The idle sprite is static. Give the model a natural breath between blinks.
export function mappySteps(sequences) {
  return sequences.map((cells,i)=>i===0 ? 144 : cells.length)
}

// Keep the game's last hold, but use the approved six poses instead of a spin.
export function deathBeats(cells) {
  const still=cells.lastIndexOf(10)+1
  if(still<=0 || cells[still]!==11) throw new Error('Unexpected Mappy death sequence')
  return {still}
}
