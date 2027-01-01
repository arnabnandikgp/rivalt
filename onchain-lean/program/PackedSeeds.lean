import PackedWrite

namespace Program.PackedSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr)
open OwnerScratch (Below pair writeWord writePair)
open BankSetupSearch (base Scratch)
variable {s t u v w : SvmState} {x m pos y z p pid ix : Ptr} {a b d : Row}

def args (s : SvmState) (m pos ix : Ptr) :=
  let p := base s
  let t := {s with stackSp := p}
  let v := (t.writeU64 (p+145) 0x765f73726564726f).writeU8 (p+153) 49
  let w := pair v p 0 (p+145) 9
  let u := pair w p 16 (keyPtr m) 32
  let r := pair u p 32 (keyPtr pos) 32
  pair r p 48 (ix+8) 1

def prepare (m pos ix : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x765f73726564726f
  storeU8 buf 153 49
  Owner.seed buf 0 (buf+145) 9
  Owner.seed buf 16 (keyPtr m) 32
  Owner.seed buf 32 (keyPtr pos) 32
  Owner.seed buf 48 (ix+8) 1
  return buf

theorem built : prepare m pos ix s = .ok (base s) (args s m pos ix) := rfl

theorem digit {off : Ptr} (pre : Below s t p) (room : p.toNat+off.toNat+1 ≤ s.stackSp.toNat) :
    Below s (t.writeU8 (p+off) 49) p := by
  have limit := s.stackSp.toNat_lt
  have addr := u64_add_toNat_noWrap (a := p) (b := off) (by omega)
  refine ⟨pre.sp,?_⟩
  intro j ge
  exact ((FundChunk.byte t (p+off) 49).write.frame j (by
    unfold inSpanNat;change ¬ (_ ∧ j.toNat < _ + 1);omega)).trans (pre.keep j ge)

theorem layout (room : 160 ≤ s.stackSp.toNat) (m pos ix : Ptr) :
    Scratch s (args s m pos ix) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 145 0x765f73726564726f (by change (base s).toNat+145+8 ≤ _;omega)
  have d := digit (off := 153) tag (by change (base s).toNat+153+1 ≤ _;omega)
  have f := writePair d 0 (base s+145) 9 (by change (base s).toNat+0+16 ≤ _;omega)
  have g := writePair f 16 (keyPtr m) 32 (by change (base s).toNat+16+16 ≤ _;omega)
  have h := writePair g 32 (keyPtr pos) 32 (by change (base s).toNat+32+16 ≤ _;omega)
  exact ⟨room,writePair h 48 (ix+8) 1 (by change (base s).toNat+48+16 ≤ _;omega),rfl⟩

theorem pay : PackedStart.allocate x m pos y z pid ix s =
    ProducerSeeds.pay x y z pid 4 6349 (prepare m pos ix) s := by
  cases eq : ProducerEnroll.fresh y z s <;>
    simp only [PackedStart.allocate,ProducerSeeds.pay,Bind.bind,SolanaM.bind,eq] <;> rfl

end Program.PackedSeeds
