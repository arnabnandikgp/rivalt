import PlacementChosen
import PackedSeeds

namespace Program.PlacementPageFind
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OwnerScratch GovernInput
open AccountImage (KeyAt)
open CollectSequence (bind refused)
variable {s t u : SvmState} {dest buf n pid m pos number : Ptr} {k : Key} {b : UInt8} {used : Nat}
open PlacementFindResult (find result)

def args (s : SvmState) (m pos number : Ptr) :=
  let q := s.stackSp-80
  let a := {s with stackSp := q}
  let a := (a.writeU64 (q+64) 0x765f73726564726f).writeU8 (q+72) 49
  let a := pair a q 0 (q+64) 9
  let a := pair a q 16 m 32
  let a := pair a q 32 pos 32
  pair a q 48 number 1

def prepare (m pos number : Ptr) : SolanaM Ptr := do
  let q ← stackAlloc 80
  storeU64 q 64 0x765f73726564726f
  storeU8 q 72 49
  Owner.seed q 0 (q+64) 9
  Owner.seed q 16 m 32
  Owner.seed q 32 pos 32
  Owner.seed q 48 number 1
  return q

def answer (s : SvmState) (dest pid m pos number : Ptr) :=
  result dest (tryFindProgramAddress (s.stackSp-80) 4 pid dest (dest+32) (args s m pos number))

theorem setup (s : SvmState) (m pos number : Ptr) :
    prepare m pos number s = .ok (s.stackSp-80) (args s m pos number) := rfl

theorem run :
    PlacementAddresses.page dest pid m pos number s =
      find (s.stackSp-80) 4 pid dest (args s m pos number) := by
  have parts : PlacementAddresses.page dest pid m pos number =
      (prepare m pos number >>= fun q => find q 4 pid dest) := by
    simp only [prepare,find,GovernRole.assoc,CreateInvoke.pureBind]
    rfl
  rw [parts,bind (setup s m pos number)]

theorem frame (room : 80 ≤ s.stackSp.toNat) (m pos number : Ptr) : Frame s (args s m pos number) 80 := by
  let q := s.stackSp-80
  have top : q.toNat+80 = s.stackSp.toNat := by
    unfold q
    rw [u64_sub_toNat_noWrap (by exact room),show (80:Ptr).toNat = 80 by rfl];omega
  have a : Below s {s with stackSp := q} q := ⟨rfl,fun _ _ => rfl⟩
  have f := writeWord a 64 0x765f73726564726f (by change q.toNat+64+8 ≤ _;omega)
  have d := PackedSeeds.digit (off:=72) f (by change q.toNat+72+1 ≤ _;omega)
  have g := writePair d 0 (q+64) 9 (by change q.toNat+0+16 ≤ _;omega)
  have h := writePair g 16 m 32 (by change q.toNat+16+16 ≤ _;omega)
  have j := writePair h 32 pos 32 (by change q.toNat+32+16 ≤ _;omega)
  have last := writePair j 48 number 1 (by change q.toNat+48+16 ≤ _;omega)
  exact ⟨top,last.keep,rfl⟩

theorem returned (fr : Frame s t used) (room : 80 ≤ t.stackSp.toNat)
    (space : dest.toNat+33 ≤ s.stackSp.toNat) (ok : answer t dest pid m pos number = some (k,b)) :
    ∃ v, PlacementAddresses.page dest pid m pos number t = .ok b v ∧ KeyAt v dest k ∧
      v.readU8 (dest+32) = b ∧ Frame s v (used+80) := by
  simp only [run]
  exact PlacementFindResult.returned (compose fr (frame room m pos number)) space ok

theorem missing (no : answer t dest pid m pos number = none) :
    ∃ code v, PlacementAddresses.page dest pid m pos number t = .err code v := by
  simp only [run]
  exact PlacementFindResult.missing no

end Program.PlacementPageFind
