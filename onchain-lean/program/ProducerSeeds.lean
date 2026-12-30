import ProducerWrites
import FirmEnrollOpen
import CreateMargin

namespace Program.ProducerSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
open ProducerRegistration (marginSeeds registrationSeeds)
variable {s t u v w args : SvmState} {o d y pid msg count space : Ptr}
    {owner dst sys : Raw} {env : Governance.Env} {seeds : List Bytes}
    {balance : UInt64} {b : UInt8} {ix : Bytes}

open OwnerScratch

def regArgs (s : SvmState) (msg : Ptr) :=
  let buf := base s
  let t := {s with stackSp := buf}
  let u := pair (t.writeU64 (buf+145) 0x72656b616d) buf 0 (buf+145) 5
  pair u buf 16 (msg+8) 4

theorem margin (room : 160 ≤ s.stackSp.toNat) (o msg : Ptr) :
    Scratch s (CreateMargin.args s o msg) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 145 0x6e696772616d (by change (base s).toNat+145+8 ≤ _;omega)
  have first := writePair tag 0 (base s+145) 6 (by change (base s).toNat+0+16 ≤ _;omega)
  have second := writePair first 16 (AccountView.keyPtr o) 32
    (by change (base s).toNat+16+16 ≤ _;omega)
  exact ⟨room,writePair second 32 (msg+8) 4 (by change (base s).toNat+32+16 ≤ _;omega),rfl⟩

theorem registration (room : 160 ≤ s.stackSp.toNat) (msg : Ptr) :
    Scratch s (regArgs s msg) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 145 0x72656b616d (by change (base s).toNat+145+8 ≤ _;omega)
  have first := writePair tag 0 (base s+145) 5 (by change (base s).toNat+0+16 ≤ _;omega)
  exact ⟨room,writePair first 16 (msg+8) 4 (by change (base s).toNat+16+16 ≤ _;omega),rfl⟩

def pay (o d y pid count space : Ptr) (seed : SolanaM Ptr) : SolanaM UInt8 := do
  ProducerEnroll.fresh d y
  let buf ← seed
  let k ← MakerInit.derive d pid buf count
  Create.invoke o d y pid space buf
  return k

def first (o msg : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x6e696772616d
  Owner.seed buf 0 (buf+145) 6
  Owner.seed buf 16 (AccountView.keyPtr o) 32
  Owner.seed buf 32 (msg+8) 4
  return buf

def second (msg : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x72656b616d
  Owner.seed buf 0 (buf+145) 5
  Owner.seed buf 16 (msg+8) 4
  return buf

theorem firstStep : first o msg s = .ok (base s) (CreateMargin.args s o msg) := rfl
theorem secondStep : second msg s = .ok (base s) (regArgs s msg) := rfl

theorem firstPay : ProducerEnroll.newMargin o d y pid msg s =
    pay o d y pid 3 1698 (first o msg) s := by
  cases eq : ProducerEnroll.fresh d y s <;>
    simp only [ProducerEnroll.newMargin,pay,Bind.bind,SolanaM.bind,eq] <;> rfl

theorem secondPay : ProducerEnroll.newRegistration o d y pid msg s =
    pay o d y pid 2 215 (second msg) s := by
  cases eq : ProducerEnroll.fresh d y s <;>
    simp only [ProducerEnroll.newRegistration,pay,Bind.bind,SolanaM.bind,eq] <;> rfl

end Program.ProducerSeeds
