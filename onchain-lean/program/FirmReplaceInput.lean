import FirmReplaceAccess

namespace Program.FirmReplaceInput
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u v post : SvmState} {p o a b c pid ix len count : Ptr}
  {owner reg cap book out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open FirmReplaceRoute
open FirmWriteRule (records registered publish)
open FirmReplaceBank
variable (h : Context s p xs len e keys)
open FirmReplaceAccess

theorem suffix {j : Nat} (wire : ValidSerializedInput s p xs len)
    (im : BytesAt t (OwnerPair.message p xs) (message s p xs len)) (wide : j ≤ len.toNat) :
    BytesAt t (OwnerPair.message p xs+UInt64.ofNat j) ((message s p xs len).drop j) ∧
    (OwnerPair.message p xs+UInt64.ofNat j).toNat = (OwnerPair.message p xs).toNat+j ∧
    (len-UInt64.ofNat j).toNat = ((message s p xs len).drop j).length := by
  have high := wire.noWrap
  have baseEq : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    wire.accPtr_toNat (Nat.le_refl _)
  have first : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have offset : (OwnerPair.message p xs+UInt64.ofNat j).toNat = (OwnerPair.message p xs).toNat+j :=
    u64_add_ofNat_toNat_noWrap (by omega)
  have small : (UInt64.ofNat j).toNat = j := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  refine ⟨⟨?_,?_⟩,offset,?_⟩
  · rw [offset,List.length_drop,message,length];omega
  · have span := Output.slice (t := t) (q := OwnerPair.message p xs+UInt64.ofNat j)
      im j (len.toNat-j) (fun i _ => by rw [UInt64.add_assoc,← UInt64.ofNat_add])
    rw [List.take_of_length_le (by rw [List.length_drop,message,length];exact Nat.le_refl _)] at span
    exact span
  · rw [u64_sub_toNat_noWrap (by rw [small];exact wide),small,List.length_drop,message,length]

abbrev acct (p : Ptr) (xs : List SerializedAccSpec) := data (accPtr p xs 3)
abbrev body (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (message s p xs len).drop 16
abbrev expected (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  FirmRule.value (message s p xs len) 8
abbrev depth (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  word (row s p xs 2) 158

include h

theorem inner (ok : gate p len xs s = .ok () t) :
    FirmInstalledWriter.Outcome t (acct p xs) e (row s p xs 3) (body s p xs len)
      (expected s p xs len) (depth s p xs) (update p len xs t) ∧ Frame s (MakerClock.stamp t) 344 := by
  obtain ⟨four,orig,pre,fr⟩ := entered h ok
  have sz := FirmRule.size pre.2.2.1
  have wide := pre.2.2.2.2.2
  have lane := MakerHeader.later (FirmReplaceBank.image h (i := 2) (by omega) (orig 2 (by omega))) fr
  have bookIm := MakerHeader.later (FirmReplaceBank.image h (i := 3) (by omega) (orig 3 (by omega))) fr
  obtain ⟨hi,im,_⟩ := BankLayout.instruction h.input.wire h.input.low
  have now := OwnerScratch.keepInput im hi (below fr)
  obtain ⟨bs,offset,lenEq⟩ := suffix h.input.wire now wide
  have afterBook := (BankSlot.setup h.input.wire h.input.low (BankTable.member (i := 3) (by omega))
    (orig 3 (by omega))).2
  have size := sz
  rw [row,BankTable.size] at size
  rw [size] at afterBook
  have level := fr.level
  have room := h.room
  have align := h.align
  have low := h.input.low
  have tr := fr.trace
  simp only [traceOf,Prod.mk.injEq] at tr
  have input : FirmAfterScan.Input t (acct p xs) (OwnerPair.message p xs+16)
      (row s p xs 3) (body s p xs len) e :=
    ⟨bookIm.bytes,sz,bs,Nat.le_trans afterBook (offset.symm ▸ Nat.le_add_right _ _),bookIm.above,
      ⟨by omega,by omega,by omega,tr.2.1.trans h.slot,by rw [tr.1,h.time]⟩,h.prior four orig pre.2.2.1⟩
  have seq : loadU64 (OwnerPair.message p xs) 8 t = .ok (expected s p xs len) t :=
    congrArg (fun v => SvmStep.ok v t) (FirmRun.read now 8 (by rw [message,length];exact wide))
  have ep : loadU64 (data (accPtr p xs 2)) 158 t = .ok (depth s p xs) t :=
    congrArg (fun v => SvmStep.ok v t) (OwnerRead.wordAt lane.bytes 158
      (by rw [(FirmPermit.sizes pre.1).2];decide))
  rw [update,MakerClock.bind seq,MakerClock.bind ep]
  exact ⟨FirmInstalledWriter.complete input lenEq,compose fr (FirmAfterScan.clock input).2.2⟩

end Program.FirmReplaceInput
