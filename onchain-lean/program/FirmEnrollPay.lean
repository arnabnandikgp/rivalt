import FirmEnrollRoute

namespace Program.FirmEnrollPay
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open FirmEnrollRoute
variable {env : Governance.Env}
open OwnerScratch
def argsOf (s : SvmState) (b : Ptr) :=
  let buf := base s
  let t := {s with stackSp := buf}
  let u := pair (t.writeU32 (buf+145) 0x6d726966) buf 0 (buf+145) 4
  pair u buf 16 (name b) 32

theorem scratch (room : 160 ≤ s.stackSp.toNat) (b : Ptr) :
    Scratch s (argsOf s b) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := RegisterLookup.writeFour start 145 0x6d726966
    (by change (base s).toNat+145+4 ≤ _;omega)
  have first := writePair tag 0 (base s+145) 4 (by change (base s).toNat+0+16 ≤ _;omega)
  exact ⟨room,writePair first 16 (name b) 32 (by change (base s).toNat+16+16 ≤ _;omega),rfl⟩

def Open (s t : SvmState) (o b c y pid : Ptr) (k : UInt8) :=
  fresh o c y s = .ok () s ∧ ∃ u, MakerInit.derive c pid (base s) 2 (argsOf s b) = .ok k u ∧
    Create.invoke o c y pid 1750 (base s) u = .ok () t

theorem stationary (ok : fresh o c y s = .ok () t) : t = s := by
  simp only [fresh,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff] at ok
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,check,rest⟩ := ok
  obtain ⟨rfl,_⟩ := CPI.checkSystemProg_sound _ _ _ check
  simp only [AccountView.isExecutable,Owner.check,require_ok_iff,requireKeyEq_ok_iff,
    AccountView.lamports,AccountView.dataLen,rawLoadU64,rawLoadU8,bind_ok_iff,pure_ok_iff,
    SvmStep.ok.injEq] at rest
  grind

theorem paid :
    pay o b c y pid s = .ok bump t ↔ Open s t o b c y pid bump := by
  have step : seed b s = .ok (base s) (argsOf s b) := rfl
  rw [pay,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨w,check,body⟩
    have idem := stationary check
    subst w
    rw [MakerClock.bind step,bind_ok_iff] at body
    obtain ⟨k,v,found,call⟩ := body
    rw [bind_ok_iff,OwnerContext.one] at call
    obtain ⟨post,op,last⟩ := call
    rw [pure_ok_iff] at last
    obtain ⟨rfl,rfl⟩ := last
    exact ⟨check,_,found,op⟩
  · rintro ⟨check,v,found,call⟩
    refine ⟨s,check,?_⟩
    rw [MakerClock.bind step,MakerClock.bind found,MakerClock.bind call]
    rfl

end Program.FirmEnrollPay
