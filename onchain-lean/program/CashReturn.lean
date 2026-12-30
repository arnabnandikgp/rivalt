import CashWitness

namespace Program.CashReturn
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan CashReload CashRoute

/-! The classic token runtime supplies only the token record update.
The ledger, margin, event and counters are derived separately. -/
structure Order (p : Slots) : Prop where
  distinct : p.m ≠ p.w
  marginKey : (AccountView.keyPtr p.m).toNat+32 ≤ (AccountView.dataPtr p.m).toNat
  ml : (AccountView.dataPtr p.m).toNat+1698 ≤ (AccountView.dataPtr p.l).toNat
  lv : (AccountView.dataPtr p.l).toNat+76 ≤ (AccountView.dataPtr p.v).toNat
  vw : (AccountView.dataPtr p.v).toNat+165 ≤ (AccountView.keyPtr p.w).toNat
  wk : (AccountView.keyPtr p.w).toNat+32 ≤ (AccountView.dataPtr p.w).toNat

structure Paid (s t : SvmState) (p : Slots) (y : Rows) (wallet vault : Ptr) : Prop where
  reload : Reload t p y wallet vault
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    ¬inSpanNat (AccountView.dataPtr p.v) 165 j → ¬inSpanNat (AccountView.dataPtr p.w) 165 j →
    t.mem j = s.mem j

structure Return (s t : SvmState) (p : Slots) (y : Rows) (n : Ptr) (w : Bool)
    (wallet vault : Ptr) : Prop extends Paid s t p y wallet vault where
  layout : EventBuffer.Layout t
  level : t.stackSp.toNat ≤ s.stackSp.toNat
  clock : t.slot = s.slot
  logs : t.logs = s.logs
  calls : ∃ inv call, t.cpiTrace = s.cpiTrace ++ [inv] ∧ t.cpiCalls = s.cpiCalls ++ [call] ∧
    CashCall.Matches call (CashEntry.request (context y) n w)

variable {s t : SvmState} {p : Slots} {y : Rows} {r : Runtime}
    {wallet vault n : Ptr} {w : Bool}

theorem funds (ret : Paid s t p y wallet vault) (im : Images s p r y) (ord : Order p) :
    CashStore.Images t (AccountView.dataPtr p.m) (AccountView.dataPtr p.l) y.m y.l (balances y) := by
  obtain ⟨_,_,ml,lv,vw,wk⟩ := ord
  have below (j : Ptr) (hi : s.stackSp.toNat ≤ j.toNat)
      (lo : j.toNat < (AccountView.dataPtr p.v).toNat) : t.mem j = s.mem j :=
    ret.keep _ hi (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  refine ⟨FundEvent.move im.m.bytes ?_,FundEvent.move im.l.bytes ?_,im.ms,im.ls,ml,rfl,rfl,rfl,rfl,rfl,rfl⟩
  · rw [im.ms]
    intro j lo hi
    exact below j (Nat.le_trans im.m.above lo) (by omega)
  · rw [im.ls]
    intro j lo hi
    exact below j (Nat.le_trans im.l.above lo) (by omega)

theorem view (ret : Return s t p y n w wallet vault) (im : Images s p r y) (ord : Order p)
    (auth : CashAccounts.authorized r (context y)) :
    CashOutput.View t p.m (AccountView.dataPtr p.l) p.w (context y) y.m wallet := by
  obtain ⟨distinct,mk,ml,lv,vw,wk⟩ := ord
  have key := im.m.info.address
  have step : (AccountView.dataPtr p.w+64).toNat = (AccountView.dataPtr p.w).toNat+64 :=
    u64_add_ofNat_toNat_noWrap (k := 64) (by have f := im.w.bytes.fits;rw [im.ws] at f;omega)
  refine ⟨ret.layout,distinct,auth.2.2.2.1,auth.2.1,
    ⟨Nat.le_trans ret.level key.above,FundEvent.move key.bytes ?_⟩,
    ret.reload.w.info.address,CashReload.read ret.reload.w im.ws,mk,ml,by omega,by omega⟩
  rw [width]
  intro j lo hi
  exact ret.keep j (Nat.le_trans key.above lo) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)

end Program.CashReturn
