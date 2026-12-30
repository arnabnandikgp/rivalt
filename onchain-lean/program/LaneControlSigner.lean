import LaneControlPermit
import MakerInitSeeds

namespace Program.LaneControlSigner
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

open OwnerScratch
open BankSetupSearch (base Scratch)
variable {b c pid buf : Ptr} {id : Key}

def args (s : SvmState) (b : Ptr) :=
  let h := base s
  let t := {s with stackSp := h}
  let u := (t.writeU64 (h+145) 0x74635f72656b616d).writeU16 (h+153) 0x6c72
  let v := pair u h 0 (h+145) 10
  pair v h 16 (data b+46) 32

def step (s : SvmState) (b pid : Ptr) :=
  CreateFind.lookup (args s b) (base s) 2 pid

def search (s : SvmState) (b pid : Ptr) := CreateFind.result (base s) (step s b pid)

theorem scratch (room : 160 ≤ s.stackSp.toNat) (b : Ptr) :
    Scratch s (args s b) := by
  have top := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 145 0x74635f72656b616d (by change (base s).toNat+145+8 ≤ _;omega)
  have suffix := CashVaultBuffer.writeHalf tag 153 0x6c72 (by change (base s).toNat+153+2 ≤ _;omega)
  have a := writePair suffix 0 (base s+145) 10 (by change (base s).toNat+0+16 ≤ _;omega)
  exact ⟨room,writePair a 16 (data b+46) 32 (by change (base s).toNat+16+16 ≤ _;omega),rfl⟩

def make (c b pid : Ptr) : SolanaM Ptr := do
  let seeds ← stackAlloc 160
  LaneControl.find c b pid seeds
  return seeds

theorem unpack : make c b pid s = .ok buf t ↔
    buf = base s ∧ ∃ k, Create.find c pid (base s) 2 (args s b) = .ok k t := by
  have eq : make c b pid s =
      (MakerInit.derive c pid (base s) 2 >>= fun _ => pure (base s)) (args s b) := by
    simp only [make,LaneControl.find,GovernRole.assoc,CreateInvoke.pureBind]
    rfl
  rw [eq]
  simp only [bind_ok_iff,pure_ok_iff,MakerInitSeeds.derived]
  grind

variable (room : 160 ≤ s.stackSp.toNat) (hc : Address.Stored s (name c) id)
include room hc

theorem result : make c b pid s = .ok buf t ↔
    buf = base s ∧ (search s b pid).map Prod.fst = some id ∧
    ∃ u, step s b pid = .ok 0 u ∧ t = CreateFind.finish u (base s) 2 := by
  have top := BankSetupSearch.level room
  have keep : ∀ u, step s b pid = .ok 0 u → AccountImage.KeyAt u (name c) id := by
    intro u ok
    exact (keepInput hc.bytes hc.above (BankSetupSearch.preserved (scratch room b) ok).1).data
  have bound : (base s).toNat+160 ≤ 2^64 := by rw [top];exact Nat.le_of_lt s.stackSp.toNat_lt
  have find := CreateFind.returned (d:=c) (pid:=pid) (count:=2) bound (by decide) keep
  simp only [unpack,find,search,step,Option.map_eq_some_iff]
  grind

theorem frame (ok : make c b pid s = .ok buf t) : Frame s t 160 := by
  have top := BankSetupSearch.level room
  have src := scratch room b
  obtain ⟨_,_,u,lookup,rfl⟩ := (result room hc).mp ok
  have pre := (BankSetupSearch.preserved src lookup).1
  have first := writePair pre (2*16) (base s+144) 1 (by change (base s).toNat+32+16 ≤ _;omega)
  have second := writePair first 96 (base s) 3 (by change (base s).toNat+96+16 ≤ _;omega)
  refine ⟨by change u.stackSp.toNat+160 = _;rw [pre.sp,top],second.keep,?_⟩
  have quiet := CollectCall.quiet lookup
  exact quiet

end Program.LaneControlSigner
