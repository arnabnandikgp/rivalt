import BankObservationDecision

namespace Program.BankObservationInputs
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m st a code : Ptr} {profile : UInt8} {keys : Nat → Key}

structure Records (xs : List SerializedAccSpec) (id : Pubkey) : Prop where
  domain : Field xs 0 82 id
  market : Field xs 1 83 id
  state : Field xs 2 51 id
  risk : Field xs 3 243 id

theorem domain (room : 88 ≤ s.stackSp.toNat) (ok : Create.domainRecord d pid s = .ok () t) :
    Checked s d pid 82 ∧ Frame s t 88 := by
  change (Govern.record d pid 82 0x1b7329923fe7bfa7 >>= fun _ => domainKey d pid) s = _ at ok
  rw [bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,head,key⟩ := ok
  obtain ⟨check,rfl⟩ := BankObserved.header head
  exact ⟨check,BankLookup.domain room key⟩

theorem checks (h : BankObserved.Input s p xs len) (room : 416 ≤ s.stackSp.toNat)
    (count : 4 ≤ xs.length) (ok : auth (slots p xs i len) profile (start s) = .ok () t) :
    Records xs (receiver s p xs len) ∧ Frame s t 416 := by
  have beginFrame : Frame s (start s) 40 :=
    ⟨BankRefreshPost.clock (by omega),fun _ _ => rfl,rfl⟩
  simp only [auth,Observe.inputs,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,dom,v,mk,w,snap,tail⟩ := ok
  have same : t = w := by
    simp [loadU8,rawLoadU8,require_ok_iff] at tail
    grind
  subst t
  obtain ⟨dc,fd⟩ := domain (by have := beginFrame.level;omega) dom
  have f : Frame s u 128 := compose beginFrame fd
  obtain ⟨mc,⟨_,g,sc⟩,market⟩ := BankActiveFront.market (by have := f.level;omega) mk
  have second : Frame s v 304 := compose f market
  obtain ⟨ac,fr⟩ := BankActiveChecks.risk (by have := second.level;omega) snap
  exact ⟨⟨BankDescriptor.passed h (by omega) beginFrame dc,
    BankDescriptor.passed h (by omega) f mc,BankDescriptor.passed h (by omega) (compose f g) sc,
    BankDescriptor.passed h (by omega) second ac⟩,compose second fr⟩

end Program.BankObservationInputs
