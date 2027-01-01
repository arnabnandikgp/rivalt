import TopUpInsuranceAlias
import CashPacket

namespace Program.TopUpInsuranceInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (slots resolve)
open TopUpInsuranceHeader (Images)
open TopUpInsuranceCheck (Original Linked)
open MarketReservesInput (Reference Fresh fresh)
open BankTable (descriptor member)
open BankSlot (Slot)
open StartInput (Input)
open OrderInput (name)
variable {i : Nat} {r : Row}
open TopUpInsuranceAlias (many slot bundleRows Originals splitSlots)
open TopUpInsuranceWire (Slots)
open CpiInvokeAuto

def views (q : Slots) : CashPacket.Views := ⟨q.token,q.source,q.mint,q.vault,q.g⟩

structure Space (q : Slots) (b : Bundle) : Prop where
  funder : (keyPtr q.g).toNat+32 ≤ (dataPtr q.market).toNat
  market : (dataPtr q.market).toNat+b.market.raw.data.length ≤ (dataPtr q.ins).toNat
  insurance : (dataPtr q.ins).toNat+b.ins.raw.data.length ≤ (keyPtr q.vault).toNat
  key : (keyPtr q.vault).toNat+32 ≤ (dataPtr q.vault).toNat
  wallet : (dataPtr q.vault).toNat+165 ≤ (dataPtr q.source).toNat
  live : ∀ v ∈ CashPacket.views (views q), AccWindow v

variable (h : Input s p len xs rt (bundleRows b rest))
include h

theorem space (o : Originals xs) : Space (slots p xs len) b := by
  have count := many h
  have get (i : Nat) (lt : i < 9) (ne : i ≠ 5) :=
    BankFundSpace.slot h.bank (i:=i) (by omega) (o i lt ne)
  obtain ⟨_,_,_,_,g,_⟩ := get 0 (by decide) (by decide)
  obtain ⟨_,_,_,m,_,_⟩ := get 2 (by decide) (by decide)
  obtain ⟨_,_,_,d,_,_⟩ := get 3 (by decide) (by decide)
  obtain ⟨_,_,_,v,k,_⟩ := get 6 (by decide) (by decide)
  obtain ⟨_,_,_,w,_,_⟩ := get 7 (by decide) (by decide)
  have first := BankFundSpace.prior h.bank (i:=0) (j:=2) (by decide) (by omega)
    (o _ (by decide) (by decide))
  have last := BankFundSpace.prior h.bank (i:=6) (j:=7) (by decide) (by omega)
    (o _ (by decide) (by decide))
  have market := (BankSpan.bounds h.bank.wire (member (i:=2) (by omega))
    (o _ (by decide) (by decide))).limit
  have ins := (BankSpan.bounds h.bank.wire (member (i:=3) (by omega))
    (o _ (by decide) (by decide))).limit
  have between := BankFundSpace.monotone h.bank (i:=4) (j:=6) (by decide) (by omega)
  rw [← (slot h (i:=2) (r:=b.market) (by decide) (o _ (by decide) (by decide)) rfl).2] at market
  rw [← (slot h (i:=3) (r:=b.ins) (by decide) (o _ (by decide) (by decide)) rfl).2] at ins
  rw [show 2+1 = 3 by rfl] at market
  rw [show 3+1 = 4 by rfl] at ins
  have window (i : Nat) (bound : i < 9) (ne : i ≠ 5) : AccWindow (accPtr p xs i) := by
    obtain ⟨_,lo,_,_,hi⟩ := BankLayout.slot h.bank.wire (member (i:=i) (by omega)) (o i bound ne)
    exact AccWindow.of_inAccMem88 ⟨Nat.le_trans (show STACK_MEM_HI.toNat ≤ ACC_MEM_LO.toNat by decide) lo,
      by omega⟩
  refine ⟨?_,?_,?_,?_,?_,?_⟩
  · simp only [slots];omega
  · simp only [slots];omega
  · simp only [slots];omega
  · simp only [slots];omega
  · simp only [slots];omega
  · intro x mem
    simp only [CashPacket.views,views,slots,List.mem_cons,List.not_mem_nil,or_false] at mem
    rcases mem with rfl|rfl|rfl|rfl <;> exact window _ (by decide) (by decide)

variable (ref : Reference xs (bundleRows b rest))
include ref

theorem authority (o : Original s (slots p xs len)) :
    Address.Stored s (keyPtr (resolve s (slots p xs len))) b.auth.raw.account.key := by
  obtain ⟨orig,nonzero⟩ := (TopUpInsuranceAlias.splitSlots h).mp o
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
    have pos : 0 < (s.mem (accPtr p xs 5)).toNat := Nat.pos_of_ne_zero (fun e => nonzero.1 (UInt8.toNat_inj.mp e))
    rcases show s.mem (accPtr p xs 5) = 1 ∨ s.mem (accPtr p xs 5) = 2 ∨
        s.mem (accPtr p xs 5) = 3 ∨ s.mem (accPtr p xs 5) = 4 by simp only [← UInt8.toNat_inj]
          <;> change (s.mem (accPtr p xs 5)).toNat = 1 ∨ (s.mem (accPtr p xs 5)).toNat = 2 ∨
            (s.mem (accPtr p xs 5)).toNat = 3 ∨ (s.mem (accPtr p xs 5)).toNat = 4
          <;> omega with k|k|k|k
    · simp only [resolve,slots,k]
      exact (slot h (i:=1) (r:=b.domain) (by decide) (orig _ (by decide) (by decide)) rfl).1.info.address
    · simp only [resolve,slots,k]
      exact (slot h (i:=2) (r:=b.market) (by decide) (orig _ (by decide) (by decide)) rfl).1.info.address
    · simp only [resolve,slots,k]
      exact (slot h (i:=3) (r:=b.ins) (by decide) (orig _ (by decide) (by decide)) rfl).1.info.address
    · simp only [resolve,slots,k]
      exact (slot h (i:=4) (r:=b.mint) (by decide) (orig _ (by decide) (by decide)) rfl).1.info.address
  · next notDup =>
    simp only [resolve,slots,mark]
    exact (slot h (i:=5) (r:=b.auth) (by decide) (Bool.eq_false_iff.mpr notDup) rfl).1.info.address


theorem linked : Linked s (slots p xs len) rt b := by
  refine ⟨TopUpInsuranceAlias.original h ref,?_⟩
  intro o
  obtain ⟨orig,_⟩ := splitSlots h |>.mp o
  exact ⟨⟨h.bank.low,by rw [←h.receiver];exact (BankLayout.instruction h.bank.wire h.bank.low).2.2,
    (slot h (i:=1) (r:=b.domain) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=2) (r:=b.market) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=3) (r:=b.ins) (by decide) (orig _ (by decide) (by decide)) rfl).1⟩,
    ⟨(slot h (i:=4) (r:=b.mint) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=6) (r:=b.vault) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=7) (r:=b.source) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    (slot h (i:=8) (r:=b.token) (by decide) (orig _ (by decide) (by decide)) rfl).1⟩,
    (slot h (i:=0) (r:=b.g) (by decide) (orig _ (by decide) (by decide)) rfl).1,
    authority h ref o⟩

end Program.TopUpInsuranceInput
