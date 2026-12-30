import LaneControlSigner
import ProducerBank

namespace Program.LaneControlReady
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneControlRoute
open MakerDynamic (data name)
open GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankOriginal (Unique)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : LaneControlRule.Env} {keys : Nat → Key}

open LaneControlFront (Front image)

theorem prepared {l q : Ptr} {a : Raw} {msg : Bytes}
    (rowIn : BytesAt s (data l) a.data) (req : BytesAt s q msg)
    (size : a.data.length = 191) (wide : 493 ≤ msg.length) (t : SvmState) :
    LaneControl.prepare l q s = .ok () t ↔ LaneControlDepth.clear a msg ∧ t = s := by
  have depth := read64 rowIn 158 (by omega)
  have reserved := read64 rowIn 150 (by omega)
  have exp := read64 req 16 (by omega)
  simp only [LaneControl.prepare,bind_ok_iff,loadU64,rawLoadU64,SvmStep.ok.injEq,
    require_ok_iff,Bool.and_eq_true,beq_iff_eq,LaneControlDepth.clear,LaneControlWire.depth]
  rw [← depth,← reserved,← exp]
  have zero (a : UInt64) : a.toNat = 0 ↔ a = 0 := by rw [← UInt64.toNat_inj];rfl
  simp only [UInt64.toNat_inj,zero]
  grind

def Last (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  493 ≤ len.toNat ∧
  ProducerRule.check (row s p xs 4) (row s p xs 5) (key (row s p xs 1) 174) = none ∧
  LaneControlDepth.clear (row s p xs 2) (message s p xs len)

variable (tab : BankTable.Table s p xs len) (n : xs.length = 7)
include tab n

theorem late (first : Front s p xs e) (fr : Frame s t 376)
    (room : 1200 ≤ s.stackSp.toNat) (alignment : s.stackSp.toNat % 8 = 0) :
    Spec t (ready p len xs t) 48 (Last s p len xs) := by
  obtain ⟨r,l⟩ := FirmPermit.sizes first.2.2.2
  have space : ProducerSlice.Space t := by
    have ht := fr.level
    constructor
    · omega
    · rw [ProducerSlice.base,u64_sub_toNat_noWrap (by change 48 ≤ _;omega),
        show (48:Ptr).toNat = 48 by rfl]
      omega
  have original (i : Nat) (hi : i < 7) : ProducerBank.Original xs i :=
    ⟨by omega,tab.original _ (by omega)⟩
  have pda := ProducerBank.stored tab.wire tab.below (original 1 (by decide))
    (by rw [row,BankTable.size] at r;omega)
  have input := ProducerBank.input tab.wire tab.below (original 4 (by decide))
    (original 5 (by decide)) pda fr space
  have verified : Spec t (ProducerCode.verify (producer p xs) (code p xs)
      (data (reg p xs)+174) t) 48
      (ProducerRule.check (row s p xs 4) (row s p xs 5) (key (row s p xs 1) 174) = none) := by
    refine ⟨?_,fun _ => ProducerVerified.successFrame input⟩
    simp only [GovernProof.Success,ProducerVerified.accepted input,exists_and_left,exists_eq,and_true]
  have count : SolanaM.require (UInt64.ofNat xs.length == 7) 6000 t = .ok () t := by rw [n];rfl
  by_cases wide : 493 ≤ len.toNat
  · have fit : len ≥ 493 := UInt64.le_iff_toNat_le.mpr wide
    have width : SolanaM.require (decide (len ≥ 493)) Err.invalidInstructionData t = .ok () t := by
      rw [decide_eq_true fit];rfl
    rw [ready,MakerClock.bind width,MakerClock.bind count,Last,and_iff_right wide]
    apply combine verified (b:=0)
    intro u _ next
    have both := compose fr next
    have layout := BankLayout.instruction tab.wire tab.below
    have terms := OwnerScratch.keepInput layout.2.1 layout.1 (below both)
    apply asSpec
    exact prepared (MakerHeader.later (image tab n 2 (by decide)) both).bytes terms l
      (by rw [message,BankWire.length];exact wide)
  · have short : ¬ len ≥ 493 := fun h => wide (UInt64.le_iff_toNat_le.mp h)
    rw [ready,decide_eq_false short]
    exact ⟨iff_of_false (by rintro ⟨_,h⟩;contradiction) (fun h => wide h.1),
      by intros;contradiction⟩

end Program.LaneControlReady
