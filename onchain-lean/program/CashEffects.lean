import CashReturn

namespace Program.CashEffects
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan CashReload CashRoute CashReturn

structure Effect (s t : SvmState) (p : Slots) (y : Rows) (n : Ptr) (w : Bool) (b : Balances) : Prop where
  margin : BytesAt t (AccountView.dataPtr p.m) (CashStore.margin y.m b)
  ledger : BytesAt t (AccountView.dataPtr p.l) (writeLedger y.l.data b)
  wallet : BytesAt t (AccountView.dataPtr p.w) (write64 y.w.data 64 b.wallet)
  vault : BytesAt t (AccountView.dataPtr p.v) (write64 y.v.data 64 b.funds.vault)
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    ¬inSpanNat (AccountView.dataPtr p.m) 1698 j → ¬inSpanNat (AccountView.dataPtr p.l) 76 j →
    ¬inSpanNat (AccountView.dataPtr p.v) 165 j → ¬inSpanNat (AccountView.dataPtr p.w) 165 j →
    t.mem j = s.mem j
  logs : t.logs = (OwnerTriple.logged s [CashWire.movement (event (context y) s.slot n w b)]).logs
  calls : ∃ inv call, t.cpiTrace = s.cpiTrace ++ [inv] ∧ t.cpiCalls = s.cpiCalls ++ [call] ∧
    CashCall.Matches call (CashEntry.request (context y) n w)

variable {s t u : SvmState} {p : Slots} {y : Rows} {r : Runtime}
    {wallet vault n : Ptr} {w : Bool} {b : Balances}

theorem join (ret : Return s t p y n w wallet vault) (ord : Order p)
    (tail : CashTail.Effect t u p.m (AccountView.dataPtr p.l) y.m y.l (context y) n w b)
    (walletEq : b.wallet = wallet) (vaultEq : b.funds.vault = vault) :
    Effect s u p y n w b := by
  have ml := ord.ml
  have lv := ord.lv
  have vw := ord.vw
  have wk := ord.wk
  have top := ret.reload.v.above
  have same (j : Ptr) (lo : (AccountView.dataPtr p.v).toNat ≤ j.toNat) :=
    tail.keep j (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  have trace := tail.trace
  simp only [traceOf,Prod.mk.injEq,OwnerTriple.logged,ret.clock,ret.logs] at trace
  refine ⟨tail.margin,tail.ledger,?_,?_,?_,trace.2.2.1,?_⟩
  · rw [walletEq]
    exact FundEvent.move ret.reload.w.bytes (fun j lo _ => same _ (by omega))
  · rw [vaultEq]
    exact FundEvent.move ret.reload.v.bytes (fun j lo _ => same _ lo)
  · intro j hi m l v a
    exact (tail.keep j (Nat.le_trans ret.level hi) m l).trans (ret.keep j hi v a)
  · rw [trace.2.2.2.1,trace.2.2.2.2.1]
    exact ret.calls

def endStep (p : Slots) (y : Rows) (n : Ptr) (w : Bool) : SolanaM Unit := do
  checkTokens p
  complete p n (balances y).funds.vault w

def Finished (y : Rows) (n : Ptr) (w : Bool) (slot : Ptr) (b : Balances) :=
  finish (balances y) n w (fun _ => ⟨CashEntry.token (balances y) n w,some slot⟩) = some (b,slot)

theorem tail (ret : Return s t p y n w wallet vault) (im : Images s p r y)
    (ord : Order p) (auth : CashAccounts.authorized r (context y)) (tokens : Tokens y)
    (ready : Ready (balances y) n w) (spl : CashEntry.token (balances y) n w = some (wallet,vault)) :
    FundSpec.Spec t (endStep p y n w) (∃ out, Finished y n w s.slot out)
      (fun u => ∃ out, Finished y n w s.slot out ∧ Effect s u p y n w out) := by
  have stores := CashReturn.funds ret.toPaid im ord
  have view := CashReturn.view ret im ord auth
  have reload := (CashReload.read ret.reload.v im.vs).value
  have call := CashTail.run stores view n (balances y).funds.vault w rfl reload
  apply FundSpec.skip (recheck ret.reload tokens)
  apply call.map
  · simp only [Finished,CashPlan.result (fetch := fun _ => ⟨CashEntry.token (balances y) n w,
      some s.slot⟩) spl,ready,true_and]
    simp
  · rintro u ⟨eq,seq⟩ proof
    exact ⟨_,(CashPlan.result (fetch := fun _ => ⟨CashEntry.token (balances y) n w,some s.slot⟩)
      spl).mpr ⟨ready,eq,seq,rfl,rfl⟩,join ret ord proof rfl eq.symm⟩

end Program.CashEffects
