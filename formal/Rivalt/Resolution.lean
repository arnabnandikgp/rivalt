import Rivalt.Default
import Rivalt.Cash

namespace Rivalt.Resolution

open Cash

/-- Normal maintenance gates a transfer. The receiver starts flat, with
one atom of stress cover and one atom already reserved. -/
def accepts (h lots freeBase committed initial : Int) : Prop :=
  h ≤ 0 ∧ lots ≤ freeBase ∧ initial + 1 ≤ committed - 1

instance (h lots freeBase committed initial : Int) :
    Decidable (accepts h lots freeBase committed initial) := by unfold accepts; infer_instance

theorem ownCapacity (h q b c im : Int) (ok : accepts h q b c im) :
    (¬ accepts h q b (im+1) im) ∧ accepts h q b (im+2) im ∧
    ¬ accepts h q (q-1) c im ∧ ¬ accepts 1 q b c im := by
  unfold accepts at *
  omega

def takeover (q p cash committed reservedBase : Int) : Option (List Int) :=
  let l : Risk.Leg := ⟨q,q*100,0,0,0⟩
  let h := Risk.health l cash p 0 500
  let im := ((q.natAbs : Int) * p + 9) / 10
  if accepts h q.natAbs (3-reservedBase) committed im then
    let after := Risk.trade l (-q) (-(q*p)) (Risk.claim l p 0) 0
    some [q, q*p, after.q, after.basis, after.trading, cash + after.trading, h]
  else none

def adl (q other p i cash z : Int) : Option (List Int) := do
  let mark := p * scale
  let a := q * (mark - (100+i) * scale)
  let gain := other * (mark - 100 * scale)
  let b := gain + z * scale - other * i * scale
  let equity := cash + a
  if other ≠ -q ∨ equity ≥ 0 ∨ gain < -equity ∨ b < -equity then none else
    let signed := q * mark - equity
    let gross := Risk.side q * signed
    let lots : Int := q.natAbs
    if gross < lots * 1000000 ∨ gross > lots * 10^21 then none else
      let residual := Default.close b other mark (-signed)
      some [lots,gross,-equity,residual,cash,7*scale+cash,residual-b-a,cash,0]

/-- A reservation is charged on the bound, even if settlement later
returns whole tokens. Inputs use the current unified internal grid. -/
def charge (bound : Int) := (bound + scale - 1) / scale

theorem minimalDraw (bound : Int) (pos : 0 < bound) :
    0 < charge bound ∧ (charge bound - 1) * scale < bound ∧
    bound ≤ charge bound * scale := by
  unfold charge scale
  omega

theorem settlement (prior face bound : Int) (dust : 0 ≤ prior ∧ prior < scale)
    (valid : 0 < face ∧ face ≤ bound) :
    let held := charge bound * scale
    let returns := (prior + held - face) / scale
    let carry := (prior + held - face) % scale
    0 ≤ returns ∧ returns ≤ charge bound ∧
      held - returns * scale = face + carry - prior ∧ 0 ≤ carry ∧ carry < scale := by
  have := minimalDraw bound (by omega)
  unfold scale at *
  omega

def insured (face bound prior funded epoch matched : Int) : Option (List Int) := do
  let used := if epoch = 3 then 1 else 0
  let n := charge bound
  if face ≤ 0 ∨ face > bound ∨ epoch < 3 ∨ matched = 0 ∨ n > min funded (3-used) then none else
    let held := n * scale
    let unused := prior + held - face
    let paid := unused / scale
    let refunded := paid * scale
    some [face,0,-face,held,0,held,held,0,-refunded,-refunded,0,
      epoch,used+n,funded+2-n+paid,funded-n+paid,2+n-paid,scale+face,unused%scale]

def replay : List Int → Option (List Int)
  | [0,q,b,p,i,c,z] => adl q b p i c z
  | [1,q,p,c,k,b] => takeover q p c k b
  | [2,f,b,r,k,e,m] => insured f b r k e m
  | _ => none

end Rivalt.Resolution
