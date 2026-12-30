import TickHeader
import CollectState

namespace Program.TickAddress
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage Governance
open OwnerScratch GovernInput CollectTable CollectView TickSelect

/-! Keep the address service as a runtime input. Prove the exact scratch
footprint of the five slices and key and bump outputs. -/
def buffer (s : SvmState) := s.stackSp-128

def args (s : SvmState) (rec member : Ptr) :=
  let b := buffer s
  let t := {s with stackSp := b}
  let u := t.writeU32 (b+80) 0x6b636974
  let v := pair (pair u b 0 (b+80) 4) b 16 (rec+75) 4
  let w := pair (pair v b 32 (member+1) 1) b 48 (rec+79) 2
  pair w b 64 (member+2) 8

def search (s : SvmState) (ctx rec member : Ptr) :=
  let b := buffer s
  tryFindProgramAddress b 5 (s.readU64 ctx) (b+88) (b+120) (args s rec member)

variable {s t : SvmState} {ctx rec member : Ptr} {k : Key}

theorem depth (room : 128 ≤ s.stackSp.toNat) :
    (buffer s).toNat+128 = s.stackSp.toNat := by
  rw [buffer,UInt64.toNat_sub_of_le s.stackSp 128 (UInt64.le_iff_toNat_le.mpr room),
    show (128:Ptr).toNat = 128 by rfl]
  omega

theorem stores (rec member : Ptr) (room : 128 ≤ s.stackSp.toNat) :
    Frame s (args s rec member) 128 := by
  let b := buffer s
  have space : b.toNat+128 = s.stackSp.toNat := depth room
  have top := s.stackSp.toNat_lt
  have pos : (b+80).toNat = b.toNat+80 := u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  let u := {s with stackSp := b}
  have name : Below s (u.writeU32 (b+80) 0x6b636974) b :=
    ⟨rfl,fun j ge => MemBytes.writeU32_mem_outside u _ _ _ (by omega) (by omega)⟩
  have a := writePair name 0 (b+80) 4 (by rw [UInt64.toNat_zero];omega)
  have c := writePair a 16 (rec+75) 4 (by rw [show (16:Ptr).toNat = 16 by rfl];omega)
  have d := writePair c 32 (member+1) 1 (by rw [show (32:Ptr).toNat = 32 by rfl];omega)
  have f := writePair d 48 (rec+79) 2 (by rw [show (48:Ptr).toNat = 48 by rfl];omega)
  have g := writePair f 64 (member+2) 8 (by rw [show (64:Ptr).toNat = 64 by rfl];omega)
  exact ⟨space,g.keep,rfl⟩

theorem ran (room : 128 ≤ s.stackSp.toNat) (lo : s.stackSp.toNat ≤ ctx.toNat)
    (hi : ctx.toNat+8 ≤ 2^64) (call : search s ctx rec member = .ok 0 t) :
    derivePage ctx rec member s = .ok (buffer s,s.readU64 ctx) t := by
  have pid : (args s rec member).readU64 ctx = s.readU64 ctx :=
    MemBytes.readU64_of_mem_eq hi (fun j ge _ => (stores rec member room).keep j (by omega))
  have get : loadU64 ctx 0 (args s rec member) = .ok (s.readU64 ctx) (args s rec member) := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,pid]
  let b := buffer s
  change (do
    let id ← loadU64 ctx 0
    Owner.check ((← tryFindProgramAddress b 5 id (b+88) (b+120)) == 0)
    return (b,id) : SolanaM (Ptr × Ptr)) (args s rec member) = _
  rw [CollectSequence.bind get]
  unfold search at call
  rw [CollectSequence.bind call]
  rfl

theorem returned (room : 128 ≤ s.stackSp.toNat) (lo : s.stackSp.toNat ≤ ctx.toNat)
    (hi : ctx.toNat+8 ≤ 2^64)
    (addr : Address.result (search s ctx rec member) (buffer s+88) = some k) :
    ∃ t, derivePage ctx rec member s = .ok (buffer s,s.readU64 ctx) t ∧
      Frame s t 128 ∧ AccountImage.KeyAt t (buffer s+88) k ∧ search s ctx rec member = .ok 0 t := by
  obtain ⟨t,ok,key⟩ := (Address.returnedKey ..).mp addr
  refine ⟨t,ran room lo hi ok,?_,key,ok⟩
  have fr := stores rec member room
  have d := depth room
  have top := s.stackSp.toNat_lt
  have q : (buffer s+88).toNat = (buffer s).toNat+88 :=
    u64_add_ofNat_toNat_noWrap (k := 88) (by omega)
  have b : (buffer s+120).toNat = (buffer s).toNat+120 :=
    u64_add_ofNat_toNat_noWrap (k := 120) (by omega)
  unfold search at ok
  refine ⟨?_,?_,(CollectCall.quiet ok).trans fr.trace⟩
  · rw [tryFindProgramAddress_preservesStackSp _ _ _ _ _ _ _ _ ok]
    exact fr.level
  · intro j ge
    exact (CollectCall.preserved ok (by omega) j (by omega) (by omega)).trans (fr.keep _ ge)

end Program.TickAddress
