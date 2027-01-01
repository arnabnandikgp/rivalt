import LaneCashQuiet

namespace Program.LaneCashRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (signed selector)
open CollectSequence (bind refused)
open GovernInput (Frame)
open BankWire (message)
open LaneCashSerialInput (data)
open LaneCashFixedGuard (accounts)
open LaneCashOpen (run)
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {used : Nat} {code : Ptr}

def tag (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  SolanaM.require (len >= 8) Err.invalidInstructionData
  Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0x00b4f95295221f18)

def flags (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  SolanaM.require (len >= 33 && (← loadU8 (OwnerPair.message p xs) 16) <= 1) Err.invalidInstructionData

def openCall (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  tag p len xs
  accounts p (OwnerPair.program p xs len) xs
  flags p len xs

variable (im : BankObserved.Input s p xs len)
include im

theorem limits :
    LaneCash.entry p s =
    if 9 ≤ xs.length then
      if xs.length ≤ 255 then (openCall p len xs >>= fun _ => run p len xs) s
      else .err 6011 s
    else .err Err.notEnoughAccountKeys s := by
  have low : 9 ≤ UInt64.ofNat xs.length ↔ 9 ≤ xs.length := by
    rw [UInt64.le_iff_toNat_le,MakerRoute.countEq im.wire];rfl
  have high : UInt64.ofNat xs.length ≤ 255 ↔ xs.length ≤ 255 := by
    rw [UInt64.le_iff_toNat_le,MakerRoute.countEq im.wire];rfl
  rw [LaneCash.entry,bind (MakerRoute.num im.wire)]
  split
  · next lo =>
      have ok : SolanaM.require (UInt64.ofNat xs.length >= 9) Err.notEnoughAccountKeys s = .ok () s :=
        (require_ok_iff ..).mpr ⟨decide_eq_true (low.mpr lo),rfl⟩
      rw [bind ok]
      split
      · next hi =>
          have yes : SolanaM.require (UInt64.ofNat xs.length <= 255) 6011 s = .ok () s :=
            (require_ok_iff ..).mpr ⟨decide_eq_true (high.mpr hi),rfl⟩
          rw [bind yes,bind (ConstructiveCpiFwd.parse9_valid im.wire lo)]
          simp only [openCall,tag,flags,GovernRole.assoc]
          rfl
      · next hi =>
          have bad : SolanaM.require (UInt64.ofNat xs.length <= 255) 6011 s = .err 6011 s := by
            rw [decide_eq_false (mt high.mp hi)];rfl
          exact refused bad _
  · next lo =>
      have bad : SolanaM.require (UInt64.ofNat xs.length >= 9) Err.notEnoughAccountKeys s =
          .err Err.notEnoughAccountKeys s := by
        rw [decide_eq_false (mt low.mp lo)];rfl
      exact refused bad _

theorem selected :
    (tag p len xs s = .ok () s ∧ (message s p xs len).take 8 = selector) ∨
    (∃ code, tag p len xs s = .err code s ∧ (message s p xs len).take 8 ≠ selector) := by
  have length : (message s p xs len).length = len.toNat := BankWire.length ..
  by_cases fit : len ≥ 8
  · have yes : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp fit
    have head : s.readU64 (OwnerPair.message p xs) = 0x00b4f95295221f18 ↔
        (message s p xs len).take 8 = selector :=
      AccountImage.tagEq (BankLayout.instruction im.wire im.low).2.1 (by omega) _
    simp only [tag,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero,decide_eq_true fit,
      Owner.check,SolanaM.require,ite_true,SolanaM.pure,beq_iff_eq,head]
    split
    · next h => exact Or.inl ⟨rfl,h⟩
    · next h => exact Or.inr ⟨_,rfl,h⟩
  · refine Or.inr ⟨Err.invalidInstructionData,by rw [tag,decide_eq_false fit];rfl,?_⟩
    intro eq
    have len8 : selector.length = 8 := rfl
    rw [← eq,List.length_take,length] at len8
    exact fit (UInt64.le_iff_toNat_le.mpr (by change 8 ≤ _;omega))

theorem directed (fr : Frame s t used) (hit : (message s p xs len).take 8 = selector) :
    flags p len xs t = if signed (message s p xs len) then .ok () t else .err Err.invalidInstructionData t := by
  have length : (message s p xs len).length = len.toNat := BankWire.length ..
  have width : len ≥ 33 ↔ 33 ≤ len.toNat := by rw [ge_iff_le,UInt64.le_iff_toNat_le];rfl
  have eq : flags p len xs t = SolanaM.require
      (decide (len ≥ 33) && decide (t.readU8 (OwnerPair.message p xs+16) ≤ 1)) Err.invalidInstructionData t :=
    rfl
  rw [eq,signed,hit,length,beq_self_eq_true,Bool.true_and]
  by_cases wide : 33 ≤ len.toNat
  · have data := LaneCashSerialInput.signed im fr (by omega)
    have dir : (t.readU8 (OwnerPair.message p xs+16)).toNat = read (message s p xs len) 16 1 :=
      MakerShapeRead.byteAt data.image 16 (by omega)
    simp only [SolanaM.require,width,UInt8.le_iff_toNat_le,dir,Bool.and_eq_true,
      decide_eq_true_eq,show (1:UInt8).toNat = 1 by rfl]
    split <;> rfl
  · rw [decide_eq_false (mt width.mp wide),decide_eq_false wide]
    rfl

end Program.LaneCashRoute
