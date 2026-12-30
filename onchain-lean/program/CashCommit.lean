import CashBump

namespace Program.CashCommit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts CashEntry OwnerImage OwnerEvents FundSpec CashPlan ObserveWrite CashStore

def write (mp lp d : Ptr) : SolanaM Unit := do
  storeU64 lp 44 ((← loadU64 lp 44) + d)
  storeU64 mp 83 ((← loadU64 mp 83) + d)
  CashBump.both mp lp

variable {s : SvmState} {mp lp vp : Ptr} {m l : Raw} {b : Balances}

theorem store (h : Images s mp lp m l b) (n : UInt64) (w : Bool) (wallet : UInt64) :
    Spec s (write mp lp (delta n w)) (Counters b) (fun u =>
      Stores s u mp lp (margin m (post b n w wallet)) (ledger l (post b n w wallet))) := by
  have ml := h.ms
  have ll := h.ls
  let d := delta n w
  let t := s.writeU64 (lp+44) (b.funds.active + d)
  let u := t.writeU64 (mp+83) (b.funds.cash + d)
  have one := h.init.right h.sep 44 (b.funds.active+d)
  have active : s.readU64 (lp+44) = b.funds.active :=
    (OwnerRead.wordAt h.la 44 (by omega)).trans h.active
  have cash : t.readU64 (mp+83) = b.funds.cash :=
    (OwnerRead.wordAt one.ma 83 (by omega)).trans h.cash
  have first : storeU64 lp 44 (s.readU64 (lp+44)+d) s = .ok () t := by rw [active];rfl
  have second : storeU64 mp 83 (t.readU64 (mp+83)+d) t = .ok () u := by rw [cash];rfl
  unfold write
  apply wordThen
  apply skip first
  apply wordThen
  apply skip second
  exact CashBump.run h n w wallet (one.left h.sep 83 (b.funds.cash+d))

theorem run (h : Images s (AccountView.dataPtr mp) lp m l b)
    (n : UInt64) (w : Bool) (wallet old vault : UInt64) (pre : old = b.funds.vault)
    (reload : s.readU64 (vp+64) = vault) :
    Spec s (Cash.commit mp lp vp (delta n w) (expected old n w))
      (vault = expected b.funds.vault n w ∧ Counters b) (fun u =>
      Stores s u (AccountView.dataPtr mp) lp (margin m (post b n w wallet))
        (ledger l (post b n w wallet))) := by
  subst old
  have parts : Cash.commit mp lp vp (delta n w) (expected b.funds.vault n w) = (do
      SolanaM.require ((← loadU64 vp 64) == expected b.funds.vault n w) 6013
      write (AccountView.dataPtr mp) lp (delta n w)) := rfl
  rw [parts]
  apply wordThen
  apply requireThen (by rw [beq_iff_eq,reload])
  exact fun _ => store h n w wallet

end Program.CashCommit
