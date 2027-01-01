import LaneCashAuthorize

namespace Program.LaneCashEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (terms current)
open LaneCashHost (execute revert)
open CollectSequence (bind refused)
open OwnerTriple (logged)
open BankTable (descriptor records)
open BankWire (message)
open LaneCashSerial (fixedRows Input)
open LaneCashBankResult (Matches)
open LaneCashFixed (passive)
open LaneCashOpen (rejected)
open LaneCashRoute (openCall limits)
open LaneCashAuthorize (Services)
open LaneCashOriginal (Available)
variable {s t : SvmState} {rt : LaneCashHost.Runtime} {p len : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {i used : Nat} {code : Ptr} {slot : Raw} {msg : Bytes}
    {accountsIn : List Raw}

structure Profile (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : LaneCashHost.Runtime) (keys : Nat → Key) : Prop where
  input : BankObserved.Input s p xs len
  canonical : BankAlias.Canonical xs keys
  space : 4240 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = rt.venue.clock.slot
  time : s.unixTimestamp.toBitVec.toInt = rt.venue.clock.time
  passive : ∀ i, 9 ≤ i → i < xs.length → (descriptor xs i).isExecutable = 0
  addresses : 9 ≤ xs.length → xs.length ≤ 255 → Services s p len xs rt
  reached : ∀ (h : Input s p len xs keys) t, openCall p len xs s = .ok () t →
    xs.length ≤ 73 → current (fixedRows s p xs) (terms (message s p xs len)) = true →
    Available h rt t 824

theorem few (short : accountsIn.length < 9) : execute rt msg accountsIn = revert accountsIn [] := by
  unfold execute
  split
  · simp at short;omega
  · rfl

theorem skipped (small : xs.length < 9) (code : Ptr) :
    Matches s p len xs rt (records s p xs) (.err code s) := by
  rw [Matches,few (by rw [BankTable.count];exact small)]
  refine ⟨rfl,rfl,rfl,rfl,?_⟩
  change traceOf s = traceOf (logged s [])
  rw [OwnerTriple.noneLogged]

theorem original (profile : Profile s p len xs rt keys) (unique : BankOriginal.Unique xs) :
    Matches s p len xs rt (records s p xs) (LaneCash.entry p s) := by
  rw [limits profile.input]
  split
  · next lo =>
      split
      · next hi =>
          have space := profile.space
          have h : Input s p len xs keys :=
            ⟨profile.input,⟨unique,profile.passive⟩,profile.canonical,lo⟩
          have svc := profile.addresses lo hi
          rcases LaneCashAuthorize.decision (LaneCashAuthorize.view h svc (by omega)) svc with
            ⟨t,op,fr,front⟩|⟨code,t,err,tr,bad⟩
          · have level := fr.level
            have align := profile.aligned
            rw [bind op]
            exact LaneCashOriginal.decision (h:=h) (used:=824)
              ⟨fr,by omega,by omega,profile.slot,profile.time,front,profile.reached h t op⟩
          · rw [refused err]
            exact rejected lo tr (LaneCashAuthorize.noPlan bad) _
      · next high => exact rejected lo rfl (LaneCashOpen.noCapacity (by omega)) _
  · next low => exact skipped (by omega) _

end Program.LaneCashEntry
