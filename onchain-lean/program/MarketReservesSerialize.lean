import MarketReservesAlias

namespace Program.MarketReservesSerialize
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle)
open MarketReservesWire (slots resolve)
open MarketReservesHeader (Images Original)
open MarketReservesInput
open BankTable (descriptor)
open StartInput (Input)
open OrderRule (Row)
open OrderInput (name)
open AccountView (keyPtr)
variable {s : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row}

variable (h : Input s p len xs rt (bundleRows b rest))
    (ref : Reference xs (bundleRows b rest))
include h ref

theorem authority (o : Original s (slots p xs len)) :
    Address.Stored s (keyPtr (resolve s (slots p xs len))) b.auth.raw.account.key := by
  obtain ⟨orig,nonzero⟩ := (MarketReservesAlias.splitSlots h).mp o
  have m := many h
  have idx : 5 < xs.length := by omega
  have mark : s.mem (accPtr p xs 5) = BankWithdrawalCursor.marker xs 5 :=
    BankWithdrawalCursor.read h.bank (BankObserved.initial s) idx
  rw [BankWithdrawalCursor.marker] at mark
  split at mark
  · next dup =>
    obtain ⟨lt,eq⟩ := ref dup
    rw [← mark] at lt eq
    change Address.Stored s _ (name (bundleRows b rest) 5)
    rw [← eq]
    have pos : 0 < (s.mem (accPtr p xs 5)).toNat := Nat.pos_of_ne_zero (fun e => nonzero (UInt8.toNat_inj.mp e))
    rcases show s.mem (accPtr p xs 5) = 1 ∨ s.mem (accPtr p xs 5) = 2 ∨
        s.mem (accPtr p xs 5) = 3 ∨ s.mem (accPtr p xs 5) = 4 by simp only [← UInt8.toNat_inj]
          <;> change (s.mem (accPtr p xs 5)).toNat = 1 ∨ (s.mem (accPtr p xs 5)).toNat = 2 ∨
            (s.mem (accPtr p xs 5)).toNat = 3 ∨ (s.mem (accPtr p xs 5)).toNat = 4
          <;> omega with k|k|k|k
    · simp only [resolve,slots,k]
      exact (slot h (i:=1) (r:=b.cfg) (by decide) (orig _ (by decide) (by decide)) rfl).1.info.address
    · simp only [resolve,slots,k]
      exact (slot h (i:=2) (r:=b.domain) (by decide) (orig _ (by decide) (by decide)) rfl).1.info.address
    · simp only [resolve,slots,k]
      exact (slot h (i:=3) (r:=b.market) (by decide) (orig _ (by decide) (by decide)) rfl).1.info.address
    · simp only [resolve,slots,k]
      exact (slot h (i:=4) (r:=b.mint) (by decide) (orig _ (by decide) (by decide)) rfl).1.info.address
  · next notDup =>
    simp only [resolve,slots,mark]
    exact (slot h (i:=5) (r:=b.auth) (by decide) (Bool.eq_false_iff.mpr notDup) rfl).1.info.address

theorem linked : MarketReservesCheck.Linked s (slots p xs len) rt b := by
  refine ⟨MarketReservesAlias.original h ref,?_⟩
  intro o
  obtain ⟨orig,nonzero⟩ := (MarketReservesAlias.splitSlots h).mp o
  exact ⟨h.bank.low,by rw [←h.receiver];exact (BankLayout.instruction h.bank.wire h.bank.low).2.2,
    (slot h (i:=0) (r:=b.g) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=1) (r:=b.cfg) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=2) (r:=b.domain) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=3) (r:=b.market) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=4) (r:=b.mint) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=6) (r:=b.vault) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=7) (r:=b.ins) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=8) (r:=b.fees) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=9) (r:=b.pool) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=10) (r:=b.token) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=11) (r:=b.sys) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    authority h ref o,nonzero⟩

end Program.MarketReservesSerialize
