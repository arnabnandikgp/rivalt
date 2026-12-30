import ReleasePayment
import CollectSequence

namespace Program.ReleaseSettle
open LeanSVM LeanSVM.Verify Venue Wire CashWire Portfolio CollectAdmission ReleasePayment

/-! Relate the source settlement and the following parent check to the
single-row model. The two tick operations remain real program calls. -/
structure Prepared (s u : SvmState) (ctx p r a cash held : Ptr) (x : Row) : Prop where
  ready : ∃ t, Collect.prepare ctx (p+53) (ctx+160) s = .ok () t ∧
    Tick.before ctx r p a t = .ok () u
  totals : Totals u ctx [x]
  cashWord : u.readU64 (p+45) = cash
  heldWord : u.readU64 (p+137) = held

variable {s t u z : SvmState} {ctx p r a m cash held left n : Ptr} {x : Row}

theorem run (h : Prepared s u ctx p r a cash held x) (n : Ptr) :
    Release.settle ctx p r a n s =
      (do
        let available ← Collect.admit ctx cash held n
        Tick.after ctx r p a (available-n)
        return available-n : SolanaM Ptr) u := by
  obtain ⟨_,one,two⟩ := h.ready
  rw [Release.settle,CollectSequence.bind one,CollectSequence.bind two]
  simp only [loadU64,rawLoadU64,Bind.bind,SolanaM.bind,h.cashWord,h.heldWord]

theorem insufficient (h : Prepared s u ctx p r a cash held x)
    (no : Portfolio.plan cash.toNat held.toNat n.toNat [x] = none) :
    Release.settle ctx p r a n s = .err 6012 u := by
  rw [run h,CollectSequence.refused (show Collect.admit ctx cash held n u = .err 6012 u by
    rw [CollectAdmission.decision h.totals,no])]

theorem settled (h : Prepared s u ctx p r a cash held x) :
    Release.settle ctx p r a n s = .ok left z ↔
      ∃ available, Collect.admit ctx cash held n u = .ok available u ∧
        Tick.after ctx r p a (available-n) u = .ok () z ∧ left = available-n := by
  rw [run h,bind_ok_iff]
  simp only [bind_ok_iff,OwnerContext.one,pure_ok_iff,CollectAdmission.decision h.totals]
  cases op : Portfolio.plan cash.toNat held.toNat n.toNat [x] with
  | none => simp
  | some pair => obtain ⟨v,cs⟩ := pair; simp [and_assoc, eq_comm]

def move (ctx p r a m n : Ptr) : SolanaM (Ptr × Ptr) := do
  let left ← Release.settle ctx p r a n
  let dest ← loadU64 m 83
  SolanaM.require (dest ≤ 1000000000000000-n) 6009
  return (left,dest+n)

theorem capped (ok : Release.settle ctx p r a n s = .ok left z)
    (full : ¬ z.readU64 (m+83) ≤ 1000000000000000-n) :
    move ctx p r a m n s = .err 6009 z := by
  rw [move,CollectSequence.bind ok]
  simp [loadU64,rawLoadU64,Bind.bind,SolanaM.bind,SolanaM.require,SolanaM.fail,full]

theorem transfer {right : Ptr} (h : Prepared s u ctx p r a cash held x) :
    move ctx p r a m n s = .ok (left,right) z ↔
      Venue.Release.payment cash (z.readU64 (m+83)) held n x = some ⟨left,right,credit x⟩ ∧
      Tick.after ctx r p a left u = .ok () z := by
  rw [move,bind_ok_iff,ReleasePayment.decision h.totals]
  constructor
  · rintro ⟨l,w,ok,post⟩
    obtain ⟨av,admit,tick,rfl⟩ := (settled h).mp ok
    by_cases lim : w.readU64 (m+83) ≤ 1000000000000000-n
    · simp [loadU64,rawLoadU64,Bind.bind,SolanaM.bind,SolanaM.require,Pure.pure,
        SolanaM.pure,lim] at post
      obtain ⟨⟨rfl,rfl⟩,rfl⟩ := post
      exact ⟨⟨av,admit,lim,rfl⟩,tick⟩
    · simp [loadU64,rawLoadU64,Bind.bind,SolanaM.bind,SolanaM.require,SolanaM.fail,lim] at post
  · rintro ⟨⟨av,admit,lim,eq⟩,tick⟩
    cases eq
    exact ⟨_,_,(settled h).mpr ⟨av,admit,tick,rfl⟩,by
      simp [loadU64,rawLoadU64,Bind.bind,SolanaM.bind,SolanaM.require,lim];rfl⟩

end Program.ReleaseSettle
