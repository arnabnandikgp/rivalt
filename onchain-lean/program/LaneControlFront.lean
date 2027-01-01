import LaneControlOriginal

namespace Program.LaneControlFront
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

def Front (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : LaneControlRule.Env) :=
  (row s p xs 0).signer = true ∧ (row s p xs 2).account.writable = true ∧
  (row s p xs 6).account.writable = true ∧
  FirmWriteRule.records e.clearing.env (row s p xs 1) (row s p xs 2) = true

variable (tab : BankTable.Table s p xs len) (n : xs.length = 7)
include tab n


theorem image (i : Nat) (h : i < 7) :
    MakerHeader.Image s (accPtr p xs i) (row s p xs i) := by
  have im := BankTable.slot tab (i:=i) (by omega)
  exact ⟨im.info,Nat.le_trans tab.below im.high,im.data,by
    rw [row,BankTable.size];exact UInt64.toNat_lt _⟩

theorem start (pid : BankWire.program s p xs len = e.clearing.env.clearing)
    (t : SvmState) : gate p len xs s = .ok () t ↔ Front s p xs e ∧ t = s := by
  have who := BankTable.slot tab (i:=0) (by omega)
  have cap := BankTable.slot tab (i:=2) (by omega)
  have signer := BankTable.slot tab (i:=3) (by omega)
  have publication := BankTable.slot tab (i:=6) (by omega)
  have id : Address.Stored s (program p xs len) e.clearing.env.clearing := by
    rw [←pid]
    exact (BankLayout.instruction tab.wire tab.below).2.2
  have both := FirmPermitHeader.both (e:=e.clearing.env)
    (image tab n 1 (by decide)) (image tab n 2 (by decide)) id
  simp only [gate,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireSigner_ok_iff,requireWritable_ok_iff]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,_,⟨signed,rfl⟩,_,a,_,⟨w,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,b,rfl⟩
    obtain ⟨records,rfl⟩ := (both _).mp a
    exact ⟨⟨who.signer.mp signed,cap.writable.mp w,publication.writable.mp b,records⟩,rfl⟩
  · rintro ⟨⟨o,w,b,h⟩,rfl⟩
    exact ⟨_,⟨who.info.marker,rfl⟩,_,⟨who.signer.mpr o,rfl⟩,_,(both _).mpr ⟨h,rfl⟩,
      _,⟨cap.writable.mpr w,rfl⟩,_,⟨signer.info.marker,rfl⟩,_,⟨publication.info.marker,rfl⟩,
      publication.writable.mpr b,rfl⟩

end Program.LaneControlFront
