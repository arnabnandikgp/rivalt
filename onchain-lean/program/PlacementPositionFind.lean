import PlacementChosen

namespace Program.PlacementPositionFind
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OwnerScratch GovernInput
open AccountImage (KeyAt)
open CollectSequence (bind refused)
variable {s t u : SvmState} {dest buf n pid m id : Ptr} {k : Key} {b : UInt8} {used : Nat}
open AccountView (keyPtr dataPtr)
variable {a : Ptr} {ip ma : Raw} {e : Governance.Env}

def seeds (ma ip : Raw) :=
  [[105,115,111],Governance.asBytes ma.account.key,Governance.field ip 53 4,Governance.field ip 42 2]

def args (s : SvmState) (m a : Ptr) :=
  let q := s.stackSp-112
  let v := {s with stackSp := q}
  let v := v.writeU64 (q+64) 0x6f7369
  let v := pair v q 0 (q+64) 3
  let v := pair v q 16 m 32
  let v := pair v q 32 (a+53) 4
  pair v q 48 (a+42) 2

def operation (s : SvmState) (pid m a : Ptr) :=
  let q := s.stackSp-112
  tryFindProgramAddress q 4 pid (q+72) (q+104) (args s m a)

def address (s : SvmState) (pid m a : Ptr) :=
  Address.result (operation s pid m a) (s.stackSp-112+72)

def compareKey (q pid id : Ptr) : SolanaM Unit := do
  Owner.check ((← tryFindProgramAddress q 4 pid (q+72) (q+104)) == 0)
  requireKeyEq (q+72) id 6023

theorem run : PlacementAddresses.isolated pid m a id s =
    compareKey (s.stackSp-112) pid id (args s m a) := by
  simp only [PlacementAddresses.isolated,Bind.bind,SolanaM.bind,stackAlloc,rawStackAlloc,
    storeU64,rawStoreU64,Owner.seed]
  rfl

theorem frame (room : 112 ≤ s.stackSp.toNat) (m a : Ptr) : Frame s (args s m a) 112 := by
  let q := s.stackSp-112
  have top : q.toNat+112 = s.stackSp.toNat := by
    unfold q
    rw [u64_sub_toNat_noWrap (by exact room),show (112:Ptr).toNat = 112 by rfl];omega
  have base : Below s {s with stackSp := q} q := ⟨rfl,fun _ _ => rfl⟩
  have f := writeWord base 64 0x6f7369 (by change q.toNat+64+8 ≤ _;omega)
  have g := writePair f 0 (q+64) 3 (by change q.toNat+0+16 ≤ _;omega)
  have h := writePair g 16 m 32 (by change q.toNat+16+16 ≤ _;omega)
  have j := writePair h 32 (a+53) 4 (by change q.toNat+32+16 ≤ _;omega)
  have l := writePair j 48 (a+42) 2 (by change q.toNat+48+16 ≤ _;omega)
  exact ⟨top,l.keep,rfl⟩

theorem success (room : 112 ≤ s.stackSp.toNat)
    (ok : operation s pid m a = .ok 0 t) : Frame s t 112 := by
  have prep := frame room m a
  let q := s.stackSp-112
  have top : q.toNat+112 = s.stackSp.toNat := prep.level
  have lim := s.stackSp.toNat_lt
  have x : (q+72).toNat = q.toNat+72 := u64_add_ofNat_toNat_noWrap (k:=72) (by omega)
  have y : (q+104).toNat = q.toNat+104 := u64_add_ofNat_toNat_noWrap (k:=104) (by omega)
  exact LaneEndFind.returned (b:=q) (n:=4) (pid:=pid) (dest:=q+72) (bump:=q+104)
    prep (by omega) (by omega) ok

theorem checked (room : 112 ≤ s.stackSp.toNat) (name : Address.Stored s id k) :
    GovernCheck.Spec s (PlacementAddresses.isolated pid m a id s) 112
      (address s pid m a = some k) := by
  rw [run]
  have iff (v : SvmState) :
      compareKey (s.stackSp-112) pid id (args s m a) = .ok () v ↔
      operation s pid m a = .ok 0 v ∧ KeyAt v (s.stackSp-112+72) k := by
    simp only [compareKey,Owner.check,bind_ok_iff,OwnerContext.one,require_ok_iff,
      beq_iff_eq,requireKeyEq_ok_iff]
    constructor
    · rintro ⟨_,w,call,⟨_,⟨rfl,rfl⟩,same,rfl⟩⟩
      have returned := Address.resultKey v (s.stackSp-112+72)
      have bound := keyAfter name (success (m:=m) (a:=a) (pid:=pid) room call)
      have named := (AccountImage.keyEq returned bound.bytes.data).mp same
      exact ⟨call,named ▸ returned⟩
    · rintro ⟨op,key⟩
      exact ⟨0,v,op,v,⟨rfl,rfl⟩,(AccountImage.keyEq key (keyAfter name (success room op)).bytes.data).mpr rfl,rfl⟩
  refine ⟨?_,fun v op => success room ((iff v).mp op).1⟩
  simp only [GovernProof.Success,iff,address,Address.returnedKey]

end Program.PlacementPositionFind
