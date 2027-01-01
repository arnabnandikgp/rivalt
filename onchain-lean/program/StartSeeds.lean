import StartWrite
import ProducerStage

namespace Program.StartSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (keyPtr dataPtr)
open BankSetupSearch (base Scratch)
open OwnerScratch
variable {s : SvmState} {x m y z pid ix : Ptr} {k : Key}

def args (s : SvmState) (m ix : Ptr) :=
  let p := base s
  let t := {s with stackSp := p}
  let u := pair (t.writeU64 (p+145) 0x676e6974736572) p 0 (p+145) 7
  let v := pair u p 16 (keyPtr m) 32
  pair v p 32 (ix+8) 8

def prepare (m ix : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x676e6974736572
  Owner.seed buf 0 (buf+145) 7
  Owner.seed buf 16 (keyPtr m) 32
  Owner.seed buf 32 (ix+8) 8
  return buf

theorem built : prepare m ix s = .ok (base s) (args s m ix) := rfl

theorem layout (room : 160 ≤ s.stackSp.toNat) (m ix : Ptr) :
    Scratch s (args s m ix) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 145 0x676e6974736572 (by change (base s).toNat+145+8 ≤ _;omega)
  have first := writePair tag 0 (base s+145) 7 (by change (base s).toNat+0+16 ≤ _;omega)
  have second := writePair first 16 (keyPtr m) 32 (by change (base s).toNat+16+16 ≤ _;omega)
  exact ⟨room,writePair second 32 (ix+8) 8 (by change (base s).toNat+32+16 ≤ _;omega),rfl⟩

theorem pay : OrderStart.allocate x m y z pid ix s =
    ProducerSeeds.pay x y z pid 3 390 (prepare m ix) s := by
  cases eq : ProducerEnroll.fresh y z s <;>
    simp only [OrderStart.allocate,ProducerSeeds.pay,Bind.bind,SolanaM.bind,eq] <;> rfl

theorem recordAddress (key : Address.Stored s (keyPtr m) k) (room : 104 ≤ s.stackSp.toNat) :
    GovernCheck.Spec s (OrderStart.marginKey m pid s) 104
      (RegisterLookup.userResult s m pid = some k) := by
  let buf := s.stackSp-104
  let a := dataPtr m
  have top : buf.toNat + 104 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (104:Ptr).toNat = 104 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have f0 := writeWord start 64 0x6e696772616d (by change buf.toNat+64+8 ≤ _;omega)
  have f1 := writePair f0 0 (buf+64) 6 (by change buf.toNat+0+16 ≤ _;omega)
  have f2 := writePair f1 16 (a+42) 32 (by change buf.toNat+16+16 ≤ _;omega)
  have f3 := writePair f2 32 (a+74) 4 (by change buf.toNat+32+16 ≤ _;omega)
  have f4 := writePair f3 48 (a+9) 1 (by change buf.toNat+48+16 ≤ _;omega)
  exact MakerAddress.derived (n := 4) (pid := pid) (off := 72) key f4
    (by change buf.toNat+72+32 ≤ _;omega) top rfl

end Program.StartSeeds
