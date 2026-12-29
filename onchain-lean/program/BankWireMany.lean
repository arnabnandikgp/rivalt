import BankGrantAuthority
import BankAttachReceipt
import BankOutcome

namespace Program.BankWireMany
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple BankWireSupport
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a b d : SerializedAccSpec} (wire : ValidSerializedInput s p xs len)
    (size : 8 ≤ len)

def triple (head : Bytes) :=
  head = OwnerClose.tag ∨ head = OwnerErrors.ix ∨
  head = [165,37,22,127,153,115,111,40] ∨ head = [32,128,119,131,82,186,232,187]

variable (tag : triple ((message s p xs len).take 8))
include wire size tag

theorem distinct : ¬ BankExtra.two (s.readU64 (OwnerPair.message p xs)) := by
  have top : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    wire.accPtr_toNat (Nat.le_refl _)
  have limit := wire.noWrap
  have base : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have im : BytesAt s (OwnerPair.message p xs) (message s p xs len) := image (by omega)
  have le : 8 ≤ (message s p xs len).length := by
    rw [message,length]
    exact UInt64.le_iff_toNat_le.mp size
  rintro (retire|grant)
  · rw [(AccountImage.tagEq im le _).mp retire] at tag
    exact (by unfold triple;decide : ¬ triple OwnerRetire.closeTag) tag
  rw [(AccountImage.tagEq im le _).mp grant] at tag
  exact (by unfold triple;decide : ¬ triple OwnerGrant.tag) tag

theorem route (count : 2 < xs.length) :
    OwnerWire.entry p s =
      if UInt64.ofNat xs.length > 3 then
        if s.readU64 (afterAccsPtr p xs+8) == 0xaa4ea730f1878f3b ||
            s.readU64 (afterAccsPtr p xs+8) == 0xbbe8ba5283778020 then
          OwnerWire.extraChild (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
            (OwnerPair.program p xs len) (afterAccsPtr p xs+8) len (s.readU64 (afterAccsPtr p xs+8)) s
        else if s.readU64 (afterAccsPtr p xs+8) == 0x286f73997f1625a5 then
          OwnerWire.extraTransfer (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
            (OwnerPair.program p xs len) len s
        else if s.readU64 (afterAccsPtr p xs+8) == 0x5a17523f48bfdf74 then
          OwnerWire.extraAttach (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
            (OwnerPair.program p xs len) s
        else Owner.entry p s
      else Owner.entry p s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]; exact (UInt64.add_zero _).symm
  have after : Input.skipAccounts (accPtr p xs 0) (UInt64.ofNat xs.length) s =
      .ok (afterAccsPtr p xs) s := by simpa using wire.skipAccounts_valid 0 (Nat.zero_le _)
  have no := distinct wire size tag
  have skip : (s.readU64 (afterAccsPtr p xs+8) == 0x65c98451b3bd65eb ||
      s.readU64 (afterAccsPtr p xs+8) == 0xb580eb6c4c2e1ef2) = false := by
    apply Bool.eq_false_iff.mpr
    intro yes
    simp only [Bool.or_eq_true,beq_iff_eq] at yes
    exact no yes
  have next := wire.nextCursor_at (k := 0) (by omega)
  have last := wire.nextCursor_at (k := 1) (by omega)
  rw [BankWireExtra.select wire count]
  simp only [OwnerWire.many,Bind.bind,SolanaM.bind,first,after,rawLoadU64,wire.ixLenEq,size,
    ite_true,loadU64,UInt64.add_zero,skip,Bool.false_eq_true,ite_false]
  split
  · split
    · simp only [SolanaM.bind,next,last,Nat.reduceAdd]
      cases eq : OwnerWire.extraChild (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
          (afterAccsPtr p xs+8+len) (afterAccsPtr p xs+8) len (s.readU64 (afterAccsPtr p xs+8)) s <;> rfl
    · split
      · simp only [SolanaM.bind,next,last,Nat.reduceAdd]
        cases OwnerWire.extraTransfer (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
            (afterAccsPtr p xs+8+len) len s <;> rfl
      · split
        · simp only [SolanaM.bind,next,last,Nat.reduceAdd]
          cases OwnerWire.extraAttach (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
              (afterAccsPtr p xs+8+len) s <;> rfl
        · rfl
  · rfl

theorem forwarded (count : xs.length = 3) : OwnerWire.entry p s = Owner.entry p s := by
  rw [route wire size tag (by omega),count]
  rfl

end Program.BankWireMany
