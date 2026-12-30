import LaneControlRoute
import LaneStartOriginal

namespace Program.LaneControlOriginal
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

variable (wire : BankObserved.Input s p xs len)
include wire

theorem image {i : Nat} (hi : i < xs.length) (orig : (descriptor xs i).isDup = false) :
    MakerHeader.Image s (accPtr p xs i) (row s p xs i) := by
  have im := (BankSlot.setup wire.wire wire.low (BankTable.member hi) orig).1
  exact ⟨im.info,Nat.le_trans wire.low im.high,im.data,by
    rw [row,BankTable.size];exact UInt64.toNat_lt _⟩

theorem original (many : 7 ≤ xs.length) (start : gate p len xs s = .ok () t)
    (ok : identify p len xs t = .ok () u) :
    ∀ i, i < 7 → (descriptor xs i).isDup = false := by
  simp only [gate,FirmPublish.headers,GovernRole.assoc,bind_ok_iff,OwnerContext.one,
    requireNonDup_ok_iff,requireSigner_ok_iff,requireWritable_ok_iff] at start
  obtain ⟨_,⟨o,rfl⟩,_,⟨_,rfl⟩,_,a,_,b,_,⟨_,rfl⟩,_,⟨c,rfl⟩,_,⟨d,rfl⟩,_,rfl⟩ := start
  obtain ⟨r,rfl⟩ := FirmPermitHeader.marker a
  obtain ⟨l,rfl⟩ := FirmPermitHeader.marker b
  have init := BankObserved.initial t
  have first := BankDescriptor.original wire (i:=1) (by omega) init r
  have addr := (image wire (i:=1) (by omega) first).info.address
  simp only [identify,FirmPermitIdentity.regParts,FirmPermitIdentity.check,LaneStartAccess.linked,
    GovernRole.assoc,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireKeyEq_ok_iff,
    loadU8,rawLoadU8,SvmStep.ok.injEq,require_ok_iff] at ok
  obtain ⟨y,lookup,_,⟨_,rfl⟩,_,_,⟨_,rfl⟩,_,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨f,rfl⟩,_,⟨g,rfl⟩,_⟩ := ok
  have fr := (MakerExitLookup.regLookup (pid:=program p xs len) addr
    (by have := wire.room;omega)).frame _ lookup
  intro i hi
  have options : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 := by omega
  rcases options with h|h|h|h|h|h|h <;> subst i
  · exact BankDescriptor.original wire (by omega) init o
  · exact first
  · exact BankDescriptor.original wire (by omega) init l
  · exact BankDescriptor.original wire (by omega) init c
  · exact BankDescriptor.original wire (by omega) fr f
  · exact BankDescriptor.original wire (by omega) fr g
  · exact BankDescriptor.original wire (by omega) init d

theorem count (ok : ready p len xs t = .ok () u) :
    493 ≤ len.toNat ∧ xs.length = 7 := by
  simp only [ready,bind_ok_iff,OwnerContext.one,require_ok_iff,decide_eq_true_eq,
    beq_iff_eq] at ok
  obtain ⟨_,⟨width,rfl⟩,_,⟨n,rfl⟩,_⟩ := ok
  rw [← UInt64.toNat_inj,MakerRoute.countEq wire.wire] at n
  exact ⟨UInt64.le_iff_toNat_le.mp width,n⟩

theorem unique (ok : LaneControl.entry p s = .ok () post) : Unique xs ∧ xs.length = 7 := by
  by_cases many : 7 ≤ xs.length
  · by_cases tag : Select s p len xs
    · rw [dispatch wire.wire wire.low many tag] at ok
      simp only [LaneControlRoute.run,bind_ok_iff,OwnerContext.one] at ok
      obtain ⟨t,start,u,id,_,_,_,_,valid,_⟩ := ok
      have size := (count wire valid).2
      exact ⟨fun i hi => original wire many start id i (by omega),size⟩
    obtain ⟨_,err⟩ := wrong wire.wire wire.low many tag
    rw [err] at ok
    contradiction
  rw [small wire.wire (by omega)] at ok
  contradiction

end Program.LaneControlOriginal
