import PlacementFindResult

namespace Program.PlacementLegacyFind
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OwnerScratch GovernInput
open AccountImage (KeyAt)
open CollectSequence (bind refused)
variable {s t u : SvmState} {dest buf n pid m id : Ptr} {k : Key} {b : UInt8} {used : Nat}
open PlacementFindResult (find result)

def args (s : SvmState) (m id : Ptr) :=
  let q := s.stackSp-56
  let a := {s with stackSp := q}
  let a := a.writeU64 (q+48) 0x676e6974736572
  let a := pair a q 0 (q+48) 7
  let a := pair a q 16 m 32
  pair a q 32 id 8

def prepare (m id : Ptr) : SolanaM Ptr := do
  let q ← stackAlloc 56
  storeU64 q 48 0x676e6974736572
  Owner.seed q 0 (q+48) 7
  Owner.seed q 16 m 32
  Owner.seed q 32 id 8
  return q

def answer (s : SvmState) (dest pid m id : Ptr) :=
  result dest (tryFindProgramAddress (s.stackSp-56) 3 pid dest (dest+32) (args s m id))

theorem setup (s : SvmState) (m id : Ptr) :
    prepare m id s = .ok (s.stackSp-56) (args s m id) := rfl

theorem run :
    PlacementAddresses.legacy dest pid m id s =
      find (s.stackSp-56) 3 pid dest (args s m id) := by
  have parts : PlacementAddresses.legacy dest pid m id =
      (prepare m id >>= fun q => find q 3 pid dest) := by
    simp only [prepare,find,GovernRole.assoc,CreateInvoke.pureBind]
    rfl
  rw [parts,bind (setup s m id)]

theorem frame (room : 56 ≤ s.stackSp.toNat) (m id : Ptr) : Frame s (args s m id) 56 := by
  let q := s.stackSp-56
  have top : q.toNat+56 = s.stackSp.toNat := by
    unfold q
    rw [u64_sub_toNat_noWrap (by exact room),show (56:Ptr).toNat = 56 by rfl];omega
  have a : Below s {s with stackSp := q} q := ⟨rfl,fun _ _ => rfl⟩
  have f := writeWord a 48 0x676e6974736572 (by change q.toNat+48+8 ≤ _;omega)
  have g := writePair f 0 (q+48) 7 (by change q.toNat+0+16 ≤ _;omega)
  have h := writePair g 16 m 32 (by change q.toNat+16+16 ≤ _;omega)
  have j := writePair h 32 id 8 (by change q.toNat+32+16 ≤ _;omega)
  exact ⟨top,j.keep,rfl⟩

theorem returned (fr : Frame s t used) (room : 56 ≤ t.stackSp.toNat)
    (space : dest.toNat+33 ≤ s.stackSp.toNat) (ok : answer t dest pid m id = some (k,b)) :
    ∃ v, PlacementAddresses.legacy dest pid m id t = .ok b v ∧ KeyAt v dest k ∧
      v.readU8 (dest+32) = b ∧ Frame s v (used+56) := by
  simp only [run]
  exact PlacementFindResult.returned (compose fr (frame room m id)) space ok

theorem missing (no : answer t dest pid m id = none) :
    ∃ code v, PlacementAddresses.legacy dest pid m id t = .err code v := by
  simp only [run]
  exact PlacementFindResult.missing no

end Program.PlacementLegacyFind
