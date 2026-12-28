import OwnerScratch
import AccountImage

/-! Interpret the two address lookups using the exact syscall return
buffers. The supplied host table must cover these two lookups. -/
namespace Program.Address
open LeanSVM LeanSVM.Verify Venue CashAccounts Wire AccountImage OwnerScratch

def result (step : SvmStep UInt64) (out : Ptr) : Option Key :=
  match step with
  | .ok code t => if code = 0 then some (BitVec.ofNat 256 (decode (pub (readPubkey t out)))) else none
  | _ => none

theorem resultKey (t : SvmState) (out : Ptr) :
    KeyAt t out (BitVec.ofNat 256 (decode (pub (readPubkey t out)))) := by
  obtain ⟨bound,back⟩ := Output.recover (pub (readPubkey t out))
  have len : (pub (readPubkey t out)).length = 32 := by simp [pub,width]
  rw [len] at bound back
  rw [KeyAt,BitVec.toNat_ofNat,Nat.mod_eq_of_lt (by exact bound),back]
  exact pubAt t out

theorem returnedKey (step : SvmStep UInt64) (out : Ptr) (x : Key) :
    result step out = some x ↔ ∃ t, step = .ok 0 t ∧ KeyAt t out x := by
  constructor
  · intro h
    cases step with
    | err => contradiction
    | ok code t =>
      simp only [result] at h
      split at h
      · next eq =>
        refine ⟨t,by rw [eq],?_⟩
        rw [← Option.some.inj h]
        exact resultKey t out
      · contradiction
  · rintro ⟨t,rfl,atKey⟩
    have same := (keyEq (resultKey t out) atKey).mp rfl
    simpa only [result,ite_true] using congrArg some same

structure Stored (s : SvmState) (p : Ptr) (x : Key) : Prop where
  above : s.stackSp.toNat ≤ p.toNat
  bytes : OwnerImage.BytesAt s p (encode 32 x.toNat)

theorem check {s t : SvmState} {buf : Ptr} (below : Below s t buf)
    (n pid off key : Ptr) (x : Key) (atKey : Stored s key x)
    (room : buf.toNat + off.toNat + 32 ≤ s.stackSp.toNat) :
    (∃ u, checkKey buf n pid off key t = .ok () u) ↔
    result (createProgramAddress buf n pid (buf+off) t) (buf+off) = some x := by
  rw [returnedKey]
  have keep (u : SvmState) (ok : createProgramAddress buf n pid (buf+off) t = .ok 0 u) :
      KeyAt u key x :=
    (keepInput atKey.bytes atKey.above (addressKeep below n pid off room u ok)).data
  constructor
  · rintro ⟨u,ok⟩
    rw [checkKey,bind_ok_iff] at ok
    obtain ⟨code,w,created,rest⟩ := ok
    simp only [bind_ok_iff,OwnerContext.one,Owner.check,require_ok_iff,
      beq_iff_eq,requireKeyEq_ok_iff] at rest
    obtain ⟨v,⟨rfl,rfl⟩,same,rfl⟩ := rest
    have eq := (keyEq (resultKey u (buf+off)) (keep u created)).mp same
    exact ⟨u,created,by rw [← eq]; exact resultKey u (buf+off)⟩
  · rintro ⟨u,created,bytes⟩
    refine ⟨u,(bind_ok_iff ..).mpr ⟨0,u,created,?_⟩⟩
    have same := (keyEq bytes (keep u created)).mpr rfl
    simp [bind_ok_iff,Owner.check,require_ok_iff,requireKeyEq_ok_iff,same]

def margin (s : SvmState) (owner acc pid : Ptr) : Option Key :=
  let buf := s.stackSp-104
  result (createProgramAddress buf 4 pid (buf+72) (marginArgs s owner acc)) (buf+72)

def market (s : SvmState) (acc pid : Ptr) : Option Key :=
  let buf := s.stackSp-88
  result (createProgramAddress buf 3 pid (buf+56) (marketArgs s acc)) (buf+56)

theorem marginCheck (s : SvmState) (owner acc pid : Ptr) (x : Key)
    (atKey : Stored s (AccountView.keyPtr acc) x) (room : 104 ≤ s.stackSp.toNat) :
    (∃ t, OwnerEntry.marginAddress owner acc pid s = .ok () t) ↔ margin s owner acc pid = some x := by
  obtain ⟨pre,space⟩ := marginSetup s owner acc room
  exact check pre 4 pid 72 _ x atKey space

theorem marketCheck (s : SvmState) (acc pid : Ptr) (x : Key)
    (atKey : Stored s (AccountView.keyPtr acc) x) (room : 88 ≤ s.stackSp.toNat) :
    (∃ t, OwnerContext.address acc pid s = .ok () t) ↔ market s acc pid = some x := by
  obtain ⟨pre,space⟩ := marketSetup s acc room
  exact check pre 3 pid 56 _ x atKey space

end Program.Address
