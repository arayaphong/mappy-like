// The idle sprite is static. Give the model a natural breath between blinks.
export function mappySteps(sequences) {
  return sequences.map((cells,i)=>i===0 ? 144 : cells.length)
}

// Keep the game's last hold, but use the approved six poses instead of a spin.
export function deathBeats(cells) {
  const still=cells.lastIndexOf(10)+1
  if(still<=0 || cells[still]!==11) throw new Error('Unexpected Mappy death sequence')
  const keys=[[0,0],[32,0]]
  for(let i=0;i<3;i++){
    const t=32+42*i
    keys.push([t+11,1],[t+22,2],[t+32,3])
    if(i<2) keys.push([t+42,2])
  }
  keys.push([170,4],[187,4],[206,5])
  return {keys:keys.map(([t,pose])=>[t*still/206,pose]),still}
}
