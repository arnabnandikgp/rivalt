import MakerInitFinish
import BankSetupMap

namespace Program.MakerInitSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {pid sys dst count space : Ptr} {system : Raw} {seeds : List Bytes}
    {e : Governance.Env} {args post v : SvmState} {bump : UInt8}

open OwnerScratch

def bookArgs (s : SvmState) (owner ix : Ptr) :=
  let p := base s
  let t := {s with stackSp := p}
  let u := pair (t.writeU32 (p+145) 0x6b6f6f62) p 0 (p+145) 4
  let v := pair u p 16 (AccountView.keyPtr owner) 32
  pair v p 32 (ix+8) 32

def priceArgs (s : SvmState) (book : Ptr) :=
  let p := base s
  let t := {s with stackSp := p}
  let u := pair (t.writeU64 (p+145) 0x6563697270) p 0 (p+145) 5
  pair u p 16 (AccountView.keyPtr book) 32

theorem bookFrame (room : 160 ≤ s.stackSp.toNat) (owner ix : Ptr) :
    Scratch s (bookArgs s owner ix) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := RegisterLookup.writeFour start 145 0x6b6f6f62
    (by change (base s).toNat+145+4 ≤ _;omega)
  have first := writePair tag 0 (base s+145) 4 (by change (base s).toNat+0+16 ≤ _;omega)
  have second := writePair first 16 (AccountView.keyPtr owner) 32
    (by change (base s).toNat+16+16 ≤ _;omega)
  exact ⟨room,writePair second 32 (ix+8) 32 (by change (base s).toNat+32+16 ≤ _;omega),rfl⟩

theorem priceFrame (room : 160 ≤ s.stackSp.toNat) (book : Ptr) :
    Scratch s (priceArgs s book) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 145 0x6563697270
    (by change (base s).toNat+145+8 ≤ _;omega)
  have first := writePair tag 0 (base s+145) 5 (by change (base s).toNat+0+16 ≤ _;omega)
  exact ⟨room,writePair first 16 (AccountView.keyPtr book) 32
    (by change (base s).toNat+16+16 ≤ _;omega),rfl⟩

/-- The maker's destination mismatch reports InvalidSeeds. The successful
branch still uses the same destination equality and returned bump. -/
theorem derived :
    MakerInit.derive dst pid buf count s = .ok bump t ↔ Create.find dst pid buf count s = .ok bump t := by
  simp only [MakerInit.derive,Create.find,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff]

end Program.MakerInitSeeds
