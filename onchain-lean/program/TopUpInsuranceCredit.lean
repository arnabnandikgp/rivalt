import TopUpInsuranceHeader
import CashReload
import FundChunk

namespace Program.TopUpInsuranceCredit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (Slots slots resolve)
open BankSlot (Slot)
variable {q : Slots} {r : Row}
open CollectSequence (bind)
open FundChunk (Chunk)

/-- Only the two actual SPL outputs can justify the ledger write. -/
abbrev credit (q : Slots) (b : Bundle) (n : Ptr) :=
  TopUpInsurance.credit q.ins q.vault q.source (physical b) (wallet b) (funded b) n

def provisional (s : SvmState) (q : Slots) (b : Bundle) (n : Ptr) :=
  s.writeU64 (dataPtr q.ins+76) (funded b+n)
def finish (s : SvmState) (q : Slots) (b : Bundle) (n : Ptr) :=
  (provisional s q b n).writeU64 (dataPtr q.ins+84) (sequence b+1)

def bytes (b : Bundle) (n : Ptr) :=
  encode 8 (funded b+n).toNat ++ encode 8 (sequence b+1).toNat

structure Reload (s : SvmState) (q : Slots) (b : Bundle) (n : Ptr) : Prop where
  ins : BytesAt s (dataPtr q.ins) b.ins.raw.data
  vault : BytesAt s (dataPtr q.vault) (result b n).vault.raw.data
  source : BytesAt s (dataPtr q.source) (result b n).source.raw.data

theorem readPaid {x : Raw} (im : BytesAt s p (CashReload.paid x n).data)
    (sz : x.data.length = 165) :
    loadU64 p 64 s = .ok n s := by
  have hit := OwnerRead.wordAt (raw:=CashReload.paid x n) im 64 (by rw [CashReload.size sz];decide)
  rw [CashReload.balance sz] at hit
  simp only [loadU64,rawLoadU64]
  exact congrArg (fun y => SvmStep.ok y s) hit

theorem limit : TopUpInsurance.limit (physical b) (funded b) n s = .ok () t ↔
    limits b n ∧ t = s := by
  simp only [TopUpInsurance.limit,bind_ok_iff,OwnerContext.one,require_ok_iff,
    Bool.and_eq_true,decide_eq_true_eq,gt_iff_lt,ge_iff_le]
  have top : (0xffffffffffffffff : Ptr).toNat = 18446744073709551615 := rfl
  have cap : Cash.cap.toNat = 1000000000000000 := rfl
  have small : physical b ≤ 0xffffffffffffffff :=
    UInt64.le_iff_toNat_le.mpr (by have := (physical b).toNat_lt;omega)
  constructor
  · rintro ⟨_,⟨⟨pos,bal⟩,rfl⟩,_,⟨⟨safe,capNow⟩,rfl⟩,fit,rfl⟩
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_sub_of_le _ _ safe] at capNow
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_sub_of_le _ _ small] at fit
    have bound := UInt64.le_iff_toNat_le.mp safe
    have hi := (physical b).toNat_lt
    exact ⟨⟨UInt64.lt_iff_toNat_lt.mp pos,UInt64.le_iff_toNat_le.mp bal,by omega,by omega⟩,rfl⟩
  · rintro ⟨⟨pos,bal,ok,fit⟩,rfl⟩
    have safe : funded b ≤ Cash.cap := UInt64.le_iff_toNat_le.mpr (by omega)
    exact ⟨_,⟨⟨UInt64.lt_iff_toNat_lt.mpr pos,UInt64.le_iff_toNat_le.mpr bal⟩,rfl⟩,
      _,⟨⟨safe,by rw [UInt64.le_iff_toNat_le,UInt64.toNat_sub_of_le _ _ safe];omega⟩,rfl⟩,
      by rw [UInt64.le_iff_toNat_le,UInt64.toNat_sub_of_le _ _ small];omega,rfl⟩

theorem checked (r : Reload s q b n) (wide : 92 ≤ b.ins.raw.data.length)
    (asset : assets b) (enough : n.toNat ≤ (wallet b).toNat) :
    credit q b n s = if advances b then .ok () (finish s q b n)
      else .err 6010 (provisional s q b n) := by
  have v := readPaid (x:=b.vault.raw) (n:=physical b+n) r.vault asset.2.2.2.2.1.2.2.1
  have w := readPaid (x:=b.source.raw) (n:=wallet b-n) r.source asset.2.2.2.2.2.2.2.1
  have h : wallet b ≥ n := UInt64.le_iff_toNat_le.mpr enough
  have seq : (provisional s q b n).readU64 (dataPtr q.ins+84) = sequence b := by
    have put := StoreImage.word r.ins 76 (funded b+n) (by omega)
    exact CashBump.unchanged (a:=b.ins.raw) (i:=76) (j:=84) put.data wide (by omega) (by decide)
  have first : SolanaM.require (physical b+n == physical b+n) 6013 s = .ok () s :=
    (require_ok_iff ..).mpr ⟨beq_self_eq_true _,rfl⟩
  have second : SolanaM.require (decide (wallet b ≥ n) && (wallet b-n == wallet b-n)) 6013 s =
      .ok () s := (require_ok_iff ..).mpr ⟨by simp [h],rfl⟩
  have write : storeU64 (dataPtr q.ins) 76 (funded b+n) s = .ok () (provisional s q b n) := rfl
  rw [credit,TopUpInsurance.credit,bind v,bind first,bind w,bind second,bind write,
    OwnerProof.bumpStep,seq,Transfer.next]
  have can : sequence b < Custody.largest ↔ advances b := by
    rw [UInt64.lt_iff_toNat_lt,show Custody.largest.toNat = 18446744073709551615 by rfl]
    unfold advances;omega
  by_cases ok : advances b
  · rw [ite_eq_left ok,ite_eq_left (can.mpr ok)];rfl
  · rw [ite_eq_right ok,ite_eq_right (mt can.mp ok)]

theorem written (r : Reload s q b n) (wide : 92 ≤ b.ins.raw.data.length) :
    Chunk s (finish s q b n) (dataPtr q.ins+76) 16 (bytes b n) ∧
      BytesAt (finish s q b n) (dataPtr q.ins) (insurance b n) := by
  have fit := r.ins.fits
  have start : (dataPtr q.ins+76).toNat = (dataPtr q.ins).toNat+76 :=
    u64_add_ofNat_toNat_noWrap (k:=76) (by omega)
  have last : (dataPtr q.ins+84).toNat = (dataPtr q.ins).toNat+84 :=
    u64_add_ofNat_toNat_noWrap (k:=84) (by omega)
  have x := FundChunk.word s (dataPtr q.ins+76) (funded b+n) (by omega)
  have y := x.join (FundChunk.word _ (dataPtr q.ins+84) (sequence b+1) (by omega))
    (by rw [UInt64.add_assoc];rfl) (by omega)
  have put := StoreImage.word r.ins 76 (funded b+n) (by omega)
  exact ⟨y,(StoreImage.word put.data 84 (sequence b+1) (by rw [length64 _ _ _ (by omega)];omega)).data⟩

end Program.TopUpInsuranceCredit
