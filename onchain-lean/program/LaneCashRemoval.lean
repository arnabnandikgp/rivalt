import LaneCashReduced

namespace Program.LaneCashRemoval
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open TickDelta (leave)
open WideDivide (pack)
open CollectSequence (bind refused)
open GovernInput (Frame)
open LaneCashRemainder (valid)
open TickCell (Room)
open LaneCashPayRun (Refusal)
open FundSigned (representable)
open TickInspect (signLot)
open LaneCashCellCopy (reserve)
open LaneCashCellCount (Input)
open LaneCashReduced (dropOne)
variable {s t u v : SvmState} {p m b : Ptr} {g : Nat} {c d : Venue.Tick.Cell}
    {x : Venue.Tick.Member} {n : UInt32}

def gate (p m : Ptr) (n : UInt32) : SolanaM Unit := do
  SolanaM.require (n > 0 && !(← Wide.less (p+44) (m+59))) 6023

def run (p m : Ptr) : SolanaM Unit := do
  let b ← reserve p
  let count ← loadU32 p 0
  gate p m count
  dropOne b p m count
  LaneCashCellCheck.run b m

theorem compare (h : Input s p m c x) (fr : Frame s t 64) :
    gate p m (s.readU32 p) t = if x.cash ≤ c.cash then .ok () t else .err 6023 t := by
  obtain ⟨_,im⟩ := h.current
  have pos := h.pos
  have cnt : (s.readU32 p).toNat = c.count := congrArg Venue.Tick.Cell.count im
  have gt : 0 < s.readU32 p := UInt32.lt_iff_toNat_lt.mpr (by rw [UInt32.toNat_zero,cnt];exact pos)
  obtain ⟨_,old,fields⟩ := LaneCashCellCount.unchanged h fr
  have funds := h.limits.funds
  have backing := h.valid.2.2.1
  simp only [Venue.Tick.backed,Bool.and_eq_true,decide_eq_true_eq,Portfolio.unit] at backing
  have a : (pack x.cash : Int) = x.cash := by rw [FundSigned.cast,Int.emod_eq_of_lt (by omega) (by omega)]
  have b : (pack c.cash : Int) = c.cash := by rw [FundSigned.cast,Int.emod_eq_of_lt (by omega) (by omega)]
  rw [gate,bind (WideOperation.less t _ _),old.funds,fields.cash,decide_eq_true gt]
  by_cases enough : x.cash ≤ c.cash
  · rw [ite_eq_left enough,decide_eq_false (show ¬pack c.cash < pack x.cash by omega)];rfl
  · rw [ite_eq_right enough,decide_eq_true (show pack c.cash < pack x.cash by omega)];rfl

theorem sign (h : Input s p m c x) (fr : Frame s t 64) : signLot t m = x.q := by
  have qty := (LaneCashCellCount.unchanged h fr).2.2.qty
  have bound := h.limits.size
  rw [signLot,qty,representable _ (by omega)]

theorem decision (h : Input s p m c x) (gen : c.generation = g) :
    ((∃ d, Venue.Tick.remove c x g = some d) ∧
      ∃ v, run p m s = .ok () v ∧ Frame s v 128) ∨
    (Venue.Tick.remove c x g = none ∧ Refusal s (run p m)) := by
  obtain ⟨b,t,cp,copy⟩ := LaneCashCellCopy.run h.room
  have count := (LaneCashCellCount.unchanged h copy.frame).1
  have read : loadU32 p 0 t = .ok (s.readU32 p) t := by
    rw [← count];simp only [loadU32,rawLoadU32,UInt64.add_zero]
  have op := compare h copy.frame
  have model := LaneCashRemainder.decision (d:=leave c x) h.valid h.limits h.pos gen
  have reject (bad : ¬(x.cash ≤ c.cash ∧ valid (leave c x) x.q)) :
      Venue.Tick.remove c x g = none := by
    cases result : Venue.Tick.remove c x g with
    | none => rfl
    | some d =>
      obtain ⟨a,b,_⟩ := (LaneCashRemainder.decision h.valid h.limits h.pos gen).mp result
      exact False.elim (bad ⟨a,b⟩)
  by_cases enough : x.cash ≤ c.cash
  · rw [ite_eq_left enough] at op
    obtain ⟨u,drop,fr,level,out⟩ := LaneCashReduced.run h copy enough
    have depth := fr.level
    have top := h.room.stack
    have hi := s.stackSp.toNat_lt
    have space : Room u b 64 := ⟨by omega,by rw [level];exact Nat.le_refl _,
      by rw [level] at depth;omega⟩
    obtain ⟨v,endFr,check⟩ := LaneCashCellCheck.checked space m
    rw [out,sign h fr] at check
    cases verdict : LaneCashCellCheck.run b m u with
    | ok a z =>
      cases a
      obtain ⟨yes,rfl⟩ := (check z).mp verdict
      refine Or.inl ⟨⟨_,model.mpr ⟨enough,yes,rfl⟩⟩,z,?_,GovernInput.compose fr endFr⟩
      rw [run,bind cp,bind read,bind op,bind drop,verdict]
    | err code z =>
      have tr := LaneCashCellCheck.silent b m u
      rw [verdict] at tr
      refine Or.inr ⟨reject ?_,code,z,?_,(show traceOf z = traceOf u from tr).trans fr.trace⟩
      · intro yes
        have pass := (check v).mpr ⟨yes.2,rfl⟩
        rw [verdict] at pass;contradiction
      · rw [run,bind cp,bind read,bind op,bind drop,verdict]
  · rw [ite_eq_right enough] at op
    refine Or.inr ⟨reject (fun good => enough good.1),6023,t,?_,copy.frame.trace⟩
    rw [run,bind cp,bind read,refused op]

end Program.LaneCashRemoval
