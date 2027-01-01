import BackstopRegisterFunds
import OwnerRead

namespace Program.BackstopRegisterWalk
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open OwnerProof (emptyLeg)
open Venue.OwnerFrame (Unencumbered)

theorem one (s : SvmState) (p : Ptr) :
    BackstopRegister.leg p s = if emptyLeg s p then .ok () s else .err 6006 s := by
  simp only [BackstopRegister.leg,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,loadU64,rawLoadU64,
    SolanaM.require,emptyLeg]
  split <;> rename_i h <;> simp only [h,Bool.false_eq_true,ite_true,ite_false] <;> rfl

/-- Walk the serialized vector length. Only market and generation may remain
in a cleared row. The final session word follows the last serialized row. -/
theorem walk {data : Bytes} (im : BytesAt s p data) (n : Ptr) (start : Nat)
    (bound : start + 96*n.toNat ≤ data.length) :
    BackstopRegister.legs (p+UInt64.ofNat start) n s = .ok () t ↔
      (∀ j, j < n.toNat → Unencumbered data (start+96*j)) ∧ t = s := by
  rw [BackstopRegister.legs]
  split
  · next z => simp [z,pure_ok_iff]
  next nz =>
    have pos : 0 < n.toNat := Nat.pos_of_ne_zero (fun e => nz (UInt64.toNat_inj.mp e))
    have sub : (n-1).toNat = n.toNat-1 := by
      rw [UInt64.toNat_sub_of_le,show (1:Ptr).toNat = 1 by rfl]
      exact UInt64.le_iff_toNat_le.mpr pos
    have last := OwnerProof.correctLeg (OwnerRead.leg im (start+96*(n.toNat-1)) (by omega))
    rw [UInt64.ofNat_add,UInt64.ofNat_mul,←UInt64.add_assoc,← sub,UInt64.ofNat_toNat,
      show UInt64.ofNat 96 = 96 by rfl,sub] at last
    have prev := walk im (n-1) start (by omega)
    rw [sub] at prev
    rw [bind_ok_iff,OwnerContext.one,one]
    split
    · next yes =>
      simp only [SvmStep.ok.injEq,true_and,exists_eq_left']
      rw [prev]
      constructor
      · rintro ⟨all,rfl⟩
        refine ⟨?_,rfl⟩
        intro j h
        by_cases before : j < n.toNat-1
        · exact all j before
        · rw [show j = n.toNat-1 by omega]
          exact last.mp yes
      · rintro ⟨all,rfl⟩
        exact ⟨fun j h => all j (by omega),rfl⟩
    · next no =>
      constructor
      · rintro ⟨_,bad,_⟩;contradiction
      · rintro ⟨all,_⟩
        exact (no (last.mpr (all (n.toNat-1) (by omega)))).elim
termination_by n.toNat
decreasing_by
  rw [sub];omega

def fields (q : Slots) : SolanaM Unit := do
  let a := dataPtr q.src
  requireKeyEq (a+42) (keyPtr q.o) 2001
  requireKeyEq (a+10) (keyPtr q.d) 2001
  let n := (← loadU32 a 150).toUInt64
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU32 a 78) == 0 &&
    (← loadU8 a 82) == 0 && (← loadU64 a 91) == 0 &&
    (← loadU64 a (154+96*n)) == 0) 6006
  BackstopRegister.legs (a+154) n

theorem checked (who : Address.Stored s (keyPtr q.o) f.o.raw.account.key)
    (whereAt : Address.Stored s (keyPtr q.d) f.dom.raw.account.key)
    (im : BytesAt s (dataPtr q.src) f.src.raw.data)
    (fit : 162 + 96*Wire.read f.src.raw.data 150 4 ≤ f.src.raw.data.length) (t : SvmState) :
    fields q s = .ok () t ↔ source f ∧ t = s := by
  let a := dataPtr q.src
  let n := s.readU32 (a+150)
  have count : n.toNat = Wire.read f.src.raw.data 150 4 := read32 im 150 (by omega)
  have owner : AccountImage.KeyAt s (a+42) (key f.src.raw 42) := AccountImage.asKey im 42 (by omega)
  have domain : AccountImage.KeyAt s (a+10) (key f.src.raw 10) := AccountImage.asKey im 10 (by omega)
  have ver : s.mem (a+8) = byte f.src.raw 8 := AccountImage.asByte im 8 (by omega)
  have mode : s.readU32 (a+78) = 0 ↔ Wire.read f.src.raw.data 78 4 = 0 := by
    rw [←UInt32.toNat_inj,←read32 im 78 (by omega)];rfl
  have live : s.mem (a+82) = byte f.src.raw 82 := AccountImage.asByte im 82 (by omega)
  have held : s.readU64 (a+91) = word f.src.raw 91 := OwnerRead.wordAt im 91 (by omega)
  have last : s.readU64 (a+(154+96*n.toUInt64)) = word f.src.raw (154+96*n.toNat) := by
    have r := OwnerRead.wordAt im (154+96*Wire.read f.src.raw.data 150 4) (by omega)
    rw [UInt64.ofNat_add,UInt64.ofNat_mul,← count,← UInt32.toNat_toUInt64,UInt64.ofNat_toNat] at r
    exact r
  have slotsEq := walk im n.toUInt64 154 (by rw [UInt32.toNat_toUInt64,count];omega) (t:=t)
  rw [UInt32.toNat_toUInt64,show UInt64.ofNat 154 = 154 by rfl] at slotsEq
  have inputs : fields q s = .ok () t ↔
      (key f.src.raw 42 = f.o.raw.account.key ∧ key f.src.raw 10 = f.dom.raw.account.key ∧
      byte f.src.raw 8 = 7 ∧ Wire.read f.src.raw.data 78 4 = 0 ∧ byte f.src.raw 82 = 0 ∧
      word f.src.raw 91 = 0 ∧ word f.src.raw (154+96*n.toNat) = 0 ∧
      BackstopRegister.legs (a+154) n.toUInt64 s = .ok () t) := by
    simp [fields,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,and_assoc]
    grind [AccountImage.keyEq owner who.bytes.data,AccountImage.keyEq domain whereAt.bytes.data]
  rw [inputs,slotsEq,source,OwnerContract.clear_iff,OwnerFrame.everySlot,count]
  simp only [and_assoc]

end Program.BackstopRegisterWalk
