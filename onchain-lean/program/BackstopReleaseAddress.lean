import BackstopReleaseHeader
import BackstopExitAuthority
import LaneEndAddresses

namespace Program.BackstopReleaseAddress
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)
open BackstopReleaseRule
variable {f : Fixed} {z : Extra} {y : State} {slot : UInt64}
open BackstopReleaseRoute
open StartInput (Input)
open BankTable (descriptor)
open GovernInput (Frame)
variable {q : Slots} {i count used : Nat}

open OwnerScratch
open GovernCheck (Spec target)
open LaneEndAddresses (positionResult budgetResult)
variable {m c a b r : Ptr} {id : Key}

/-- Only the four-byte field at offset 74 is used from the capacity.
The maker derivations take the same field at offset 42. -/
theorem marketPtr (c : Ptr) : dataPtr c + 74 = dataPtr (c+32)+42 := by
  simp only [dataPtr,UInt64.add_assoc]
  rfl

theorem position (im : Address.Stored s (keyPtr a) id) (space : 120 ≤ s.stackSp.toNat) :
    Spec s (BackstopRelease.positionKey m c a pid s) 120
      (positionResult s m (c+32) a pid = some id) := by
  rw [BackstopRelease.positionKey,marketPtr c]
  exact LaneEndAddresses.positionLookup (m:=m) (l:=c+32) (pid:=pid) im space

theorem budget (im : Address.Stored s (keyPtr b) id) (space : 112 ≤ s.stackSp.toNat) :
    Spec s (BackstopRelease.budgetKey c b pid s) 112
      (budgetResult s b (c+32) pid = some id) := by
  rw [BackstopRelease.budgetKey,marketPtr c]
  exact LaneEndAddresses.budgetLookup (l:=c+32) (pid:=pid) im space

def execArgs (s : SvmState) (a r : Ptr) :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let u := t.writeU64 (buf+48) 0x63657865
  let h := pair u buf 0 (buf+48) 4
  let j := pair h buf 16 (keyPtr a) 32
  pair j buf 32 (dataPtr r+9) 1

def execResult (s : SvmState) (a r pid : Ptr) :=
  target (execArgs s a r) (s.stackSp-88) 3 pid 56

theorem exec (im : Address.Stored s (keyPtr r) id) (space : 88 ≤ s.stackSp.toNat) :
    Spec s (BackstopRelease.recordKey a r pid s) 88 (execResult s a r pid = some id) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have f0 := writeWord start 48 0x63657865 (by change buf.toNat+48+8 ≤ _;omega)
  have f1 := writePair f0 0 (buf+48) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have f2 := writePair f1 16 (keyPtr a) 32 (by change buf.toNat+16+16 ≤ _;omega)
  have f3 := writePair f2 32 (dataPtr r+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  exact MakerAddress.derived (n:=3) (pid:=pid) (off:=56) im f3
    (by change buf.toNat+56+32 ≤ _;omega) top rfl

structure Responses (s : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) : Prop where
  base : BackstopExitAuthority.Responses s q.notice rt f.notice
  position : ∀ t, Frame s t 224 →
    positionResult t q.m (q.c+32) q.p q.pid = rt.env.derive (isoSeeds f)
  execution : ∀ t, Frame s t 344 →
    execResult t q.p q.r q.pid = rt.env.derive (execSeeds f)
  budget : ∀ t, Frame s t 432 →
    budgetResult t q.b (q.c+32) q.pid = rt.env.derive (budgetSeeds f)

end Program.BackstopReleaseAddress
