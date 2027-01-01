import FeeOpen
import RegisterLookup
import ProducerStage

namespace Program.FeeOpenSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (keyPtr dataPtr)
open BankSetupSearch (base Scratch)
open OwnerScratch
variable {s : SvmState} {x m y z pid ix : Ptr} {k : Key}

def args (s : SvmState) (m ix : Ptr) :=
  let p := base s
  let t := {s with stackSp := p}
  let u := pair ((t.writeU64 (p+145) 0x6e756f635f656566).writeU32 (p+153) 0x726574) p 0 (p+145) 11
  let v := pair u p 16 (keyPtr m) 32
  pair v p 32 (ix+8) 1

def prepare (m ix : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x6e756f635f656566
  storeU32 buf 153 0x726574
  Owner.seed buf 0 (buf+145) 11
  Owner.seed buf 16 (keyPtr m) 32
  Owner.seed buf 32 (ix+8) 1
  return buf

theorem built : prepare m ix s = .ok (base s) (args s m ix) := rfl

theorem layout (room : 160 ≤ s.stackSp.toNat) (m ix : Ptr) :
    Scratch s (args s m ix) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have head := writeWord start 145 0x6e756f635f656566 (by change (base s).toNat+145+8 ≤ _;omega)
  have tag := RegisterLookup.writeFour head 153 0x726574 (by change (base s).toNat+153+4 ≤ _;omega)
  have first := writePair tag 0 (base s+145) 11 (by change (base s).toNat+0+16 ≤ _;omega)
  have second := writePair first 16 (keyPtr m) 32 (by change (base s).toNat+16+16 ≤ _;omega)
  exact ⟨room,writePair second 32 (ix+8) 1 (by change (base s).toNat+32+16 ≤ _;omega),rfl⟩

theorem fresh {t : SvmState} : FeeOpen.fresh y z s = .ok () t ↔
    ProducerEnroll.fresh y z s = .ok () t := by
  simp only [FeeOpen.fresh,ProducerEnroll.fresh,CPI.checkSystemProg,GovernRole.assoc,
    bind_ok_iff,OwnerContext.one,require_ok_iff]

theorem pay {k : UInt8} {t : SvmState} : FeeOpen.allocate x m y z pid ix s = .ok k t ↔
    ProducerSeeds.pay x y z pid 3 59 (prepare m ix) s = .ok k t := by
  rw [FeeOpen.allocate,ProducerSeeds.pay,bind_ok_iff,OwnerContext.one,bind_ok_iff,OwnerContext.one]
  apply exists_congr
  intro u
  rw [fresh]
  rfl

end Program.FeeOpenSeeds
