// The idle sprite is static. Give the model a natural breath between blinks.
export function mappySteps(sequences) {
  return sequences.map((cells,i)=>i===0 ? 144 : cells.length)
}

// Keep the game's last hold, but use the approved six poses instead of a spin.
export function deathBeats(cells) {
  const still=cells.lastIndexOf(10)+1
  if(still<=0 || cells[still]!==11) throw new Error('Unexpected Mappy death sequence')
  // At 1x each 3-tick transition takes 49.5 ms. Tuck between kicks,
  // then let the final kick settle directly into the exhausted pose.
  const start=32, halfStep=3, kicks=20
  const keys=[[0,0],[start,0]]
  for(let i=0;i<kicks;i++){
    const peak=start+(2*i+1)*halfStep
    keys.push([peak,i%2===0 ? 1 : 3])
    if(i+1<kicks) keys.push([peak+halfStep,2])
  }
  keys.push([170,4],[187,4],[206,5])
  return {keys:keys.map(([t,pose])=>[t*still/206,pose]),still}
}
