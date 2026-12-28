import RegisterCross

namespace Program.RegisterFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateBank RegisterExec

/-! The two execution records are written in stages. Between them the
validation code may change scratch memory. It cannot change account
bytes, balances or the event stream. -/

structure Layout (t : SvmState) (g d : Ptr) : Prop where
  payer : t.stackSp.toNat ≤ (g+ABI.accLamportsOffset).toNat
  dst : t.stackSp.toNat ≤ (d+ABI.accLamportsOffset).toNat
  left : (g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr d).toNat
  right : (d+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr d).toNat

structure Saved (w post : SvmState) (g d : Ptr) (out : Bytes) : Prop where
  data : BytesAt post (AccountView.dataPtr d) out
  payer : funds post g = funds w g
  dest : funds post d = funds w d
  silent : OwnerEvents.traceOf post = OwnerEvents.traceOf w
  outside : ∀ q : Ptr, w.stackSp.toNat ≤ q.toNat →
    ¬ inSpanNat (AccountView.dataPtr d) out.length q → post.mem q = w.mem q

theorem settled {w t u post : SvmState} {g d : Ptr} {n : Nat} {xs ys : Bytes}
    (h : Layout t g d) (level : t.stackSp = w.stackSp)
    (first : Updated w t (AccountView.dataPtr d) xs) (frame : GovernInput.Frame t u n)
    (last : Updated u post (AccountView.dataPtr d) ys) (len : xs.length = ys.length) :
    Saved w post g d ys := by
  have room := (AccountView.dataPtr d).toNat_lt
  have left := h.left
  have right := h.right
  refine ⟨last.data,?_,?_,last.quiet.trans (frame.trace.trans first.quiet),?_⟩
  · rw [CreateSettle.unchanged last g left,CreateGrantClock.balance (GovernInput.below frame)
      h.payer (by omega),CreateSettle.unchanged first g left]
  · rw [CreateSettle.unchanged last d right,CreateGrantClock.balance (GovernInput.below frame)
      h.dst (by omega),CreateSettle.unchanged first d right]
  · intro q above apart
    rw [last.frame _ apart,frame.keep _ (by rw [level];exact above),first.frame _ (by rw [len];exact apart)]

theorem initial {w : SvmState} {g f d pid : Ptr} {e : Env} {o m : Raw} {amount rent : Nat}
    (h : Allocated w g d pid 124 o.account.key e.runtime.clearing amount rent)
    (key : BytesAt w (AccountView.keyPtr f) (asBytes m.account.key))
    (sep : (AccountView.keyPtr f).toNat+32 ≤ (AccountView.dataPtr d).toNat) (b : UInt8) :
    ∃ t, save f d b w = .ok () t ∧ Updated w t (AccountView.dataPtr d) (base m.account.key b) ∧
      t.stackSp = w.stackSp := by
  exact written (x := m.account.key) h.zero key (.inr sep) b

end Program.RegisterFrame
