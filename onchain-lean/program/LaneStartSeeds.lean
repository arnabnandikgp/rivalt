import LaneStartHost
import ProducerStage
import RegisterLookup

namespace Program.LaneStartSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankSetupSearch (base Scratch)
open OwnerScratch
open ProducerSeeds (pay)
variable {s : SvmState} {o d y pid m r k : Ptr}

def posArgs (s : SvmState) (m k : Ptr) :=
  let buf := base s
  let t := {s with stackSp := buf}
  let u := pair (t.writeU64 (buf+145) 0x6f7369) buf 0 (buf+145) 3
  let v := pair u buf 16 (AccountView.keyPtr m) 32
  let w := pair v buf 32 (AccountView.dataPtr k+42) 4
  pair w buf 48 (buf+148) 2

def laneArgs (s : SvmState) (r k : Ptr) :=
  let buf := base s
  let t := {s with stackSp := buf}
  let a := (t.writeU64 (buf+145) 0x61635f72656b616d).writeU32 (buf+153) 0x70
  let u := pair a buf 0 (buf+145) 9
  let v := pair u buf 16 (AccountView.dataPtr r+10) 4
  let w := pair v buf 32 (AccountView.dataPtr k+42) 4
  pair w buf 48 (buf+154) 2

theorem position (room : 160 ≤ s.stackSp.toNat) (m k : Ptr) :
    Scratch s (posArgs s m k) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 145 0x6f7369 (by change (base s).toNat+145+8 ≤ _;omega)
  have iso := writePair tag 0 (base s+145) 3 (by change (base s).toNat+0+16 ≤ _;omega)
  have ma := writePair iso 16 (AccountView.keyPtr m) 32 (by change (base s).toNat+16+16 ≤ _;omega)
  have id := writePair ma 32 (AccountView.dataPtr k+42) 4 (by change (base s).toNat+32+16 ≤ _;omega)
  exact ⟨room,writePair id 48 (base s+148) 2 (by change (base s).toNat+48+16 ≤ _;omega),rfl⟩

theorem lane (room : 160 ≤ s.stackSp.toNat) (r k : Ptr) :
    Scratch s (laneArgs s r k) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have head := writeWord start 145 0x61635f72656b616d (by change (base s).toNat+145+8 ≤ _;omega)
  have tag := RegisterLookup.writeFour head 153 0x70 (by change (base s).toNat+153+4 ≤ _;omega)
  have cap := writePair tag 0 (base s+145) 9 (by change (base s).toNat+0+16 ≤ _;omega)
  have reg := writePair cap 16 (AccountView.dataPtr r+10) 4 (by change (base s).toNat+16+16 ≤ _;omega)
  have id := writePair reg 32 (AccountView.dataPtr k+42) 4 (by change (base s).toNat+32+16 ≤ _;omega)
  exact ⟨room,writePair id 48 (base s+154) 2 (by change (base s).toNat+48+16 ≤ _;omega),rfl⟩

def first (m k : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x6f7369
  Owner.seed buf 0 (buf+145) 3
  Owner.seed buf 16 (AccountView.keyPtr m) 32
  Owner.seed buf 32 (AccountView.dataPtr k+42) 4
  Owner.seed buf 48 (buf+148) 2
  return buf

def second (r k : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x61635f72656b616d
  storeU32 buf 153 0x70
  Owner.seed buf 0 (buf+145) 9
  Owner.seed buf 16 (AccountView.dataPtr r+10) 4
  Owner.seed buf 32 (AccountView.dataPtr k+42) 4
  Owner.seed buf 48 (buf+154) 2
  return buf

theorem firstStep : first m k s = .ok (base s) (posArgs s m k) := rfl
theorem secondStep : second r k s = .ok (base s) (laneArgs s r k) := rfl

theorem firstPay : LaneStartAccess.newPosition o d y pid m k s =
    pay o d y pid 4 157 (first m k) s := by
  cases eq : ProducerEnroll.fresh d y s <;>
    simp only [LaneStartAccess.newPosition,pay,Bind.bind,SolanaM.bind,eq] <;> rfl

theorem secondPay : LaneStartAccess.newLane o d y pid r k s =
    pay o d y pid 4 191 (second r k) s := by
  cases eq : ProducerEnroll.fresh d y s <;>
    simp only [LaneStartAccess.newLane,pay,Bind.bind,SolanaM.bind,eq] <;> rfl

end Program.LaneStartSeeds
