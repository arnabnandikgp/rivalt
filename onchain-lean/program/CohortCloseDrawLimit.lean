import CohortCloseDrawCharge

namespace Program.CohortCloseDrawLimit
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open CohortCloseRule (header)
open CohortCloseView (width)
open CohortCloseSettlement (budget gross)
open AccountView (dataPtr)
open FlatDefaultRule (prior custody available scale cap)
open WideValue (join)
open LaneEndSigns (wordNat)
open SweepFeesEligible (load requireStep)
variable {q : CohortCloseWire.Slots} {b : CohortCloseRule.Bundle} {k : CohortClosePlan.Quote}
variable {s t u v : SvmState} {p x g : Ptr} {rt : StartRule.Runtime} {a : Bytes}
open CohortCloseDrawInput (Input amount fits)
open CohortCloseDrawCharge (eligible charge charged)

abbrev reserve (b : CohortCloseRule.Bundle) (k : CohortClosePlan.Quote) :=
  let f := b.cash
  prior f < scale ∧ available f + prior f ≤ custody f * scale ∧
  available f + prior f + k.draw * scale ≤ cap * scale ∧ custody f + k.draw < 2^64

theorem decomposed : budget b k ↔ eligible b k ∧ reserve b k := by
  simp only [budget,eligible,reserve,and_assoc]

theorem clean (im : BytesAt s p b.j.raw.data) (len : 204 ≤ b.j.raw.data.length)
    (ok : reserve b k) : word b.j.raw 140 = 0 := by
  have prior := FlatDefaultDebt.wide (a:=b.j.raw) im 132 (by omega)
  exact (FlatDefaultLimits.room (x:=word b.j.raw 132) (y:=word b.j.raw 140)
    (by rw [prior];exact ok.1)).1

theorem capacity (im : Input s q b) (hd : header rt b) (sz : k.draw ≤ cap) :
    FlatDefaultPlan.capacity (dataPtr q.pool) (dataPtr q.j) (dataPtr q.w) (amount k) s = .ok () t ↔
      reserve b k ∧ t = s := by
  have wj : 204 ≤ b.j.raw.data.length := (width hd).j
  have wp : 88 ≤ b.pool.raw.data.length := (width hd).pool
  have ww : 165 ≤ b.w.raw.data.length := (width hd).w
  have a48 : s.readU64 (dataPtr q.pool+48) = word b.pool.raw 48 :=
    OwnerRead.wordAt im.pool.image 48 (by omega)
  have a56 : s.readU64 (dataPtr q.pool+56) = word b.pool.raw 56 :=
    OwnerRead.wordAt im.pool.image 56 (by omega)
  have a132 : s.readU64 (dataPtr q.j+132) = word b.j.raw 132 :=
    OwnerRead.wordAt im.j.image 132 (by omega)
  have a140 : s.readU64 (dataPtr q.j+140) = word b.j.raw 140 :=
    OwnerRead.wordAt im.j.image 140 (by omega)
  have a64 : s.readU64 (dataPtr q.w+64) = word b.w.raw 64 :=
    OwnerRead.wordAt im.w.bytes 64 (by omega)
  have p : join (word b.pool.raw 48) (word b.pool.raw 56) = available b.cash :=
    FlatDefaultDebt.wide im.pool.image 48 (by omega)
  have r : join (word b.j.raw 132) (word b.j.raw 140) = prior b.cash :=
    FlatDefaultDebt.wide im.j.image 132 (by omega)
  rw [FlatDefaultStorage.checked (by rw [fits sz];exact sz),a48,a56,a132,a140,a64,p,r,wordNat,fits sz]
  rfl

def before (q : CohortCloseWire.Slots) (k : CohortClosePlan.Quote) : SolanaM Ptr := do
  SolanaM.require ((← loadU64 (dataPtr q.j) 140) < 0x8000000000000000) 6013
  let g ← charge q k
  FlatDefaultPlan.capacity (dataPtr q.pool) (dataPtr q.j) (dataPtr q.w) (amount k)
  return g

theorem checked (im : Input s q b) (hd : header rt b) (sz : k.draw ≤ cap) :
    before q k s = .ok g t ↔ budget b k ∧ g = UInt64.ofNat (gross b k) ∧ t = s := by
  have wj : 204 ≤ b.j.raw.data.length := (width hd).j
  have high : s.readU64 (dataPtr q.j+140) = word b.j.raw 140 :=
    OwnerRead.wordAt im.j.image 140 (by omega)
  rw [before,load,high,requireStep,decomposed]
  simp only [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,x,u,hit,v,full,done⟩
    obtain ⟨pay,rfl,rfl⟩ := (charged im hd sz).mp hit
    obtain ⟨room,rfl⟩ := (capacity im hd sz).mp full
    obtain ⟨rfl,rfl⟩ := SvmStep.ok.inj done
    exact ⟨⟨pay,room⟩,rfl,rfl⟩
  · rintro ⟨⟨pay,room⟩,rfl,rfl⟩
    exact ⟨by rw [clean im.j.image wj room];decide,_,_,(charged im hd sz).mpr ⟨pay,rfl,rfl⟩,
      _,(capacity im hd sz).mpr ⟨room,rfl⟩,rfl⟩

end Program.CohortCloseDrawLimit
