import BankWireHeader
import Venue.OwnerEnvelope

namespace Program.BankWirePair
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankPair BankWire BankCalls
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a d : SerializedAccSpec} {q width : Ptr} {o m : Raw} {data : Bytes}
    (wire : ValidSerializedInput s p [a,d] len)
    (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)

abbrev call (p : Ptr) (a d : SerializedAccSpec) (len width : Ptr) :=
  OwnerWire.pair (accPtr p [a,d] 0) (accPtr p [a,d] 1)
    (OwnerPair.program p [a,d] len) (OwnerPair.message p [a,d]) width

theorem other (valid : ValidSerializedInput s p xs len) (short : xs.length < 2) :
    OwnerWire.entry p s = .err Err.notEnoughAccountKeys s := by
  have num : Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [Input.numAccounts,rawLoadU64,valid.numAccsEq]
  have small : ¬ UInt64.ofNat xs.length >= 2 := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt valid.lenLt64]
    exact Nat.not_le_of_gt short
  simp only [OwnerWire.entry,Bind.bind,SolanaM.bind,num,SolanaM.require,decide_eq_true_eq,
    small,ite_false,SolanaM.fail]

theorem enough (s : SvmState) :
    SolanaM.require (decide ((2:Ptr) >= 2)) Err.notEnoughAccountKeys s = .ok () s := rfl

theorem take (im : BytesAt s q data) (n : Nat) : BytesAt s q (data.take n) := by
  have bound := im.fits
  refine ⟨by rw [List.length_take];omega,?_⟩
  intro i hi
  rw [List.getElem_take]
  exact im.data i (by rw [List.length_take] at hi;omega)

include wire low in
theorem close (size : 8 ≤ len)
    (tag : (message s p [a,d] len).take 8 = OwnerRetire.closeTag) :
    OwnerWire.entry p s = call p a d len 8 s := by
  have num : Input.numAccounts p s = .ok 2 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq];rfl
  have parse := wire.parse2_valid (by simp)
  have image := (BankLayout.instruction wire low).2.1
  have word : s.readU64 (OwnerPair.message p [a,d]) = 0x65c98451b3bd65eb :=
    (AccountImage.tagEq image (by rw [message,length];exact UInt64.le_iff_toNat_le.mp size) _).mpr tag
  unfold OwnerPair.message at word
  simp only [OwnerWire.entry,Bind.bind,SolanaM.bind,num,enough,show ¬ ((2:Ptr) > 2) by decide,ite_false,beq_self_eq_true,ite_true,parse,
    size,loadU64,rawLoadU64,UInt64.add_zero,word]
  cases eq : call p a d len 8 s <;> unfold call OwnerPair.program OwnerPair.message at eq <;>
    rw [eq] <;> rfl

include wire low in
theorem grant (size : 49 ≤ len)
    (tag : (message s p [a,d] len).take 8 = OwnerGrant.tag) :
    OwnerWire.entry p s = call p a d len 49 s := by
  have num : Input.numAccounts p s = .ok 2 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq];rfl
  have parse := wire.parse2_valid (by simp)
  have image := (BankLayout.instruction wire low).2.1
  have big : 8 ≤ len := UInt64.le_trans (by decide : (8:Ptr) ≤ 49) size
  have word : s.readU64 (OwnerPair.message p [a,d]) = 0xb580eb6c4c2e1ef2 :=
    (AccountImage.tagEq image (by rw [message,length];exact UInt64.le_iff_toNat_le.mp big) _).mpr tag
  unfold OwnerPair.message at word
  simp only [OwnerWire.entry,Bind.bind,SolanaM.bind,num,enough,show ¬ ((2:Ptr) > 2) by decide,ite_false,beq_self_eq_true,ite_true,parse,
    big,size,loadU64,rawLoadU64,UInt64.add_zero,word,
    show ((0xb580eb6c4c2e1ef2 : Ptr) == 0x65c98451b3bd65eb) = false by decide,
    Bool.false_eq_true,ite_false]
  cases eq : call p a d len 49 s <;> unfold call OwnerPair.program OwnerPair.message at eq <;>
    rw [eq] <;> rfl

end Program.BankWirePair
