import CollectSettle

namespace Program.CollectRow
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectLeg CollectAmounts

/-! Compose position validation and settlement after snapshot selection. -/
def run (slot a r : Ptr) : SolanaM Unit := do
  let q ← loadU64 slot 4
  Collect.position slot (size q) (short q)
  Collect.settle slot a r (size q) (short q)

def Rates (x : Row) :=
  quantum ≤ x.price ∧ x.price ≤ priceLimit ∧ x.price % quantum = 0 ∧
  within x.index priceLimit = true ∧ 0 ≤ x.maintenance ∧ x.maintenance < 10000 ∧
  x.maintenance ≤ x.initial ∧ x.initial ≤ 10000

structure Source (s : SvmState) (slot a r : Ptr) (x : Row) : Prop where
  room : 80 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ r.toNat
  next : r.toNat+64 ≤ slot.toNat
  endPos : slot.toNat+76 ≤ 2^64
  riskAbove : s.stackSp.toNat ≤ (a+181).toNat
  riskFits : Fits (a+181)
  read : leg s slot = x.leg
  index : FundSigned.signed (value s (a+181)) = x.index
  rates : Rates x

structure Result (s t : SvmState) (r : Ptr) (x : Row) : Prop where
  checkpoint : value t r = pack (settled x).checkpoint
  trade : value t (r+16) = pack (settled x).trading
  funding : value t (r+32) = pack (settled x).funding
  debt : value t (r+48) = pack (due x)
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬inSpanNat r 64 j → t.mem j = s.mem j
  level : t.stackSp.toNat+32+(if x.leg.q = 0 then 0 else 48) = s.stackSp.toNat
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s

variable {s t u : SvmState} {slot a r n : Ptr} {x : Row} {neg : Bool}

theorem validRow (h : Rates x) :
    Portfolio.valid x = true ↔ validLeg x.leg = true ∧ within (pending x) coefficientLimit = true := by
  simp only [Portfolio.valid,Bool.and_eq_true,decide_eq_true_eq]
  unfold Rates at h
  grind

theorem phase (h : Source s slot a r x) (q : n.toNat = x.leg.q.natAbs) (neg : Bool)
    (sign : neg = true ↔ x.leg.q < 0) :
    FundSpec.Spec s (Collect.position slot n neg) (validLeg x.leg = true)
      (fun t => Frame s t (CollectPosition.used n)) := by
  have room := h.room
  have above := h.above
  have next := h.next
  have space : CollectMagnitudes.Space s slot := ⟨by omega,by omega,h.endPos⟩
  have spec := CollectPosition.checked space (n := n) (neg := neg) (by rw [q,h.read])
    (by rw [h.read];exact sign)
  rw [h.read] at spec
  exact ⟨spec.iff.mpr,fun op => ⟨spec.iff.mp ⟨_,op⟩,spec.frame _ op⟩⟩

theorem reads (h : Source s slot a r x) (fr : Frame s t (CollectPosition.used n))
    (ok : validLeg x.leg = true) (q : n.toNat = x.leg.q.natAbs)
    (sign : neg = true ↔ x.leg.q < 0) : CollectPending.Inputs t slot a r n neg x := by
  have depth := fr.level
  have below : CollectPosition.used n ≤ 48 := by unfold CollectPosition.used;split <;> decide
  have above := h.above
  have next := h.next
  have finish := h.endPos
  have room := h.room
  refine ⟨⟨by omega,by omega,next,finish⟩,⟨ok,h.rates.2.2.2.1⟩,?_,?_,q,sign⟩
  · rw [← h.read]
    have keep (j : Ptr) (limit : j.toNat ≤ 60) : value t (slot+j) = value s (slot+j) := by
      have pos := u64_add_toNat_noWrap (a := slot) (b := j) (by omega)
      exact unchanged (by unfold Fits;omega) (fun i lo _ => fr.keep _ (by omega))
    have word : t.readU64 (slot+4) = s.readU64 (slot+4) := by
      have addr : (slot+4).toNat = slot.toNat+4 := u64_add_ofNat_toNat_noWrap (k := 4) (by omega)
      exact MemBytes.readU64_of_mem_eq (by omega) (fun i lo _ => fr.keep _ (by omega))
    rw [leg,leg,word,keep 12 (by decide),keep 44 (by decide),keep 60 (by decide),keep 28 (by decide)]
  · rw [unchanged (s := s) h.riskFits (fun i lo _ => fr.keep _ (Nat.le_trans h.riskAbove lo)),h.index]

theorem joined (q : n.toNat = x.leg.q.natAbs) (fr : Frame s t (CollectPosition.used n))
    (out : CollectNet.Output t u r x) : Result s u r x := by
  have cost : CollectPosition.used n = if x.leg.q = 0 then 0 else 48 := by
    unfold CollectPosition.used
    have iff : n = 0 ↔ x.leg.q = 0 := by rw [← UInt64.toNat_inj,UInt64.toNat_zero];omega
    simp only [iff]
  have depth := fr.level
  refine ⟨out.checkpoint,out.trade,out.funding,out.debt,?_,?_,out.trace.trans fr.trace⟩
  · exact fun j hi away => (out.keep j (by omega) away).trans (fr.keep j hi)
  · rw [out.level,← cost,depth]

theorem checked (h : Source s slot a r x) :
    FundSpec.Spec s (run slot a r) (Portfolio.valid x = true) (fun t => Result s t r x) := by
  let q := s.readU64 (slot+4)
  have count : (size q).toNat = x.leg.q.natAbs := by rw [← h.read];exact (quantity q).1
  have neg : short q = true ↔ x.leg.q < 0 := by rw [← h.read];exact (quantity q).2
  unfold run
  apply FundSpec.wordThen
  apply FundSpec.Spec.map _ (validRow h.rates) (fun _ _ (out : Result s _ r x) => out)
  apply (phase h count _ neg).seq
  intro t ok frame
  exact (CollectSettle.checked (reads h frame ok count neg)).map Iff.rfl
    (fun _ _ out => joined count frame out)

end Program.CollectRow
