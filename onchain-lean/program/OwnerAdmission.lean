import Address
import OwnerOutput
import Venue.OwnerContract

/-! Match the two address responses and serialized account metadata with
the inputs used by the host for attachment. -/
namespace Program.OwnerAdmission
open LeanSVM LeanSVM.Verify Venue Venue.CashWire Venue.CashAccounts Wire
open OwnerEntry OwnerOutput AccountImage OwnerScratch

abbrev pid (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  afterAccsPtr p xs + 8 + wireLength s p xs
abbrev acc (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 1
abbrev marketAcc (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 2
abbrev signer (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 0
abbrev target (a : Raw) := UInt32.ofNat (read a.data 42 4)
abbrev parentSeed (owner raw : Raw) :=
  Seed.margin owner.account.key (UInt32.ofNat (read raw.data 74 4))

structure Meta (s : SvmState) (p : Ptr) (a : Raw) : Prop where
  above : s.stackSp.toNat ≤ p.toNat
  marker : s.mem p = ABI.nonDupMarker
  address : Address.Stored s (AccountView.keyPtr p) a.account.key
  program : Address.Stored s (AccountView.ownerPtr p) a.account.program
  length : OwnerImage.BytesAt s (p+ABI.accDataLenOffset) (encode 8 a.data.length)
  room : s.stackSp.toNat ≤ (p+ABI.accDataLenOffset).toNat

structure Linked (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (r : Runtime) (owner raw listed : Raw) : Prop extends Input s p xs raw listed where
  first : s.mem (signer p xs) = ABI.nonDupMarker
  signed : s.readU8 (signer p xs+ABI.accIsSignerOffset) ≠ 0 ↔ owner.signer = true
  writable : s.readU8 (acc p xs+ABI.accIsWritableOffset) ≠ 0 ↔ raw.account.writable = true
  program : Address.Stored s (pid s p xs) r.clearing
  key : KeyAt s (AccountView.keyPtr (signer p xs)) owner.account.key
  ma : Meta s (acc p xs) raw
  termsMeta : Meta s (marketAcc p xs) listed
  dataAccount : listed.executable = false
  marginResult : r.derive (parentSeed owner raw) (byte raw 9) =
    Address.margin s (signer p xs) (acc p xs) (pid s p xs)
  marketResult : ∀ t, marginAddress (signer p xs) (acc p xs) (pid s p xs) s = .ok () t →
    r.derive (.market (target listed)) (byte listed 9) =
      Address.market t (marketAcc p xs) (pid s p xs)

theorem storedAfter {s t : SvmState} {buf p : Ptr} {k : Key}
    (x : Address.Stored s p k) (frame : Below s t buf)
    (le : t.stackSp.toNat ≤ s.stackSp.toNat) : Address.Stored t p k :=
  ⟨Nat.le_trans le x.above,keepInput x.bytes x.above frame⟩

theorem metaAfter {s t : SvmState} {buf p : Ptr} {a : Raw}
    (x : Meta s p a) (frame : Below s t buf)
    (le : t.stackSp.toNat ≤ s.stackSp.toNat) : Meta t p a :=
  ⟨Nat.le_trans le x.above,(frame.keep _ x.above).trans x.marker,
    storedAfter x.address frame le,storedAfter x.program frame le,
    keepInput x.length x.room frame,Nat.le_trans le x.room⟩

theorem readLength {s : SvmState} {p : Ptr} {a : Raw} (x : Meta s p a)
    (n : UInt64) (len : a.data.length = n.toNat) :
    s.readU64 (p+ABI.accDataLenOffset) = n := by
  have h := x.length
  rw [len] at h
  apply (tagEq h (by rw [width]; exact Nat.le_refl _) n).mpr
  rw [List.take_of_length_le (by rw [width]; exact Nat.le_refl _)]

theorem authorized {s : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {owner raw listed : Raw} (link : Linked s p xs r owner raw listed) :
    Authorized s (signer p xs) (acc p xs) (pid s p xs) ↔
      raw.account.writable = true ∧ raw.account.program = r.clearing ∧
      raw.data.take 8 = [152,17,142,195,80,196,161,48] ∧ key raw 42 = owner.account.key := by
  have size := link.size
  have prog : KeyAt s (AccountView.ownerPtr (acc p xs)) raw.account.program :=
    link.ma.program.bytes.data
  have id : KeyAt s (pid s p xs) r.clearing := link.program.bytes.data
  have tag := tagEq link.margin (by omega) 0x30a1c450c38e1198
  have own := keyEq (asKey link.margin 42 (by omega)) link.key
  simp only [Authorized,link.ma.marker,link.writable,keyEq prog id,
    readLength link.ma 1698 size,true_and]
  rw [tag,← own]
  rfl

theorem live {t : SvmState} {m : Ptr} {raw : Raw}
    (im : OwnerImage.BytesAt t m raw.data) (size : raw.data.length = 1698) :
    Live t m ↔ byte raw 8 = 7 ∧ byte raw 82 = 0 ∧ read raw.data 150 4 ≤ 16 := by
  rw [Live,← asByte im 8 (by omega),← asByte im 82 (by omega),UInt32.le_iff_toNat_le,
    ← OwnerImage.read32 im 150 (by omega)]
  rfl

theorem authority {s : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {owner raw listed : Raw} (link : Linked s p xs r owner raw listed) :
    (∃ t, Authority s p xs t) ↔ Venue.Owner.margin r owner raw = true := by
  have space := link.space
  have address := Address.marginCheck s (signer p xs) (acc p xs) (pid s p xs) _
    link.ma.address (by omega)
  rw [← link.marginResult] at address
  have after (t : SvmState) (ok : marginAddress (signer p xs) (acc p xs) (pid s p xs) s = .ok () t) :=
    live (keepInput link.margin link.aboveM (marginFrame s t _ _ _ (by omega) ok)) link.size
  simp only [Venue.Owner.margin,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,link.size,
    and_true,and_assoc]
  constructor
  · rintro ⟨t,_,signed,head,ok,active⟩
    obtain ⟨w,prog,disc,key⟩ := (authorized link).mp head
    obtain ⟨version,closed,count⟩ := (after t ok).mp active
    exact ⟨link.signed.mp signed,w,prog,disc,version,closed,count,key,
      address.mp ⟨t,ok⟩⟩
  · rintro ⟨signed,w,prog,disc,version,closed,count,key,addr⟩
    obtain ⟨t,ok⟩ := address.mpr addr
    exact ⟨t,link.first,link.signed.mpr signed,(authorized link).mpr ⟨w,prog,disc,key⟩,ok,
      (after t ok).mpr ⟨version,closed,count⟩⟩

theorem eligible {start s : SvmState} {m a : Ptr} {raw listed : Raw}
    (startMa : OwnerImage.BytesAt start m raw.data)
    (ma : OwnerImage.BytesAt s m raw.data) (terms : OwnerImage.BytesAt s a listed.data)
    (size : raw.data.length = 1698) (len : listed.data.length = 83) :
    OwnerContext.Eligible start s m a ↔ byte raw 78 = 1 ∧ byte listed 8 = 7 ∧
      byte listed 46 = 1 ∧ key listed 10 = key raw 10 := by
  rw [OwnerContext.Eligible,← asByte startMa 78 (by omega),← asByte terms 8 (by omega),
    ← asByte terms 46 (by omega),← keyEq (asKey terms 10 (by omega)) (asKey ma 10 (by omega))]
  rfl

theorem header {s : SvmState} {a id : Ptr} {listed : Raw} {r : Runtime}
    (record : Meta s a listed) (prog : Address.Stored s id r.clearing)
    (terms : OwnerImage.BytesAt s (AccountView.dataPtr a) listed.data)
    (len : listed.data.length = 83) :
    OwnerContext.Header s a id ↔ listed.account.program = r.clearing ∧
      listed.data.take 8 = [219,190,213,55,0,227,198,154] := by
  have accKey : KeyAt s (AccountView.ownerPtr a) listed.account.program := record.program.bytes.data
  have stored : KeyAt s id r.clearing := prog.bytes.data
  rw [OwnerContext.Header,keyEq accKey stored,readLength record 83 len,
    tagEq terms (by omega) 0x9ac6e30037d5bedb]
  simp only [record.marker,true_and]
  rfl

def Admitted (r : Runtime) (owner raw listed : Raw) : Prop :=
  Venue.Owner.margin r owner raw = true ∧ byte raw 78 = 1 ∧
  RiskWire.schema r listed 83 [219,190,213,55,0,227,198,154] = true ∧
  key listed 10 = key raw 10 ∧ byte listed 46 = 1 ∧
  r.derive (.market (target listed)) (byte listed 9) = some listed.account.key

theorem accounts {s : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {owner raw listed : Raw} (link : Linked s p xs r owner raw listed) :
    (∃ t u, Accounts s p xs t u) ↔ Admitted r owner raw listed := by
  have space := link.space
  have check (t : SvmState) (auth : Authority s p xs t) :
      (∃ u, Accounts s p xs t u) ↔ Admitted r owner raw listed := by
    have valid := auth.2.2.2.1
    have frame := marginFrame s t _ _ _ (by omega) valid
    have offset : t.stackSp.toNat + 104 = s.stackSp.toNat := by
      rw [frame.sp,u64_sub_toNat_noWrap (by change 104 ≤ _; omega),
        show (104:UInt64).toNat = 104 by rfl]; omega
    have le : t.stackSp.toNat ≤ s.stackSp.toNat := by omega
    have terms := keepInput link.market link.aboveA frame
    have ma := keepInput link.margin link.aboveM frame
    have listedMeta := metaAfter link.termsMeta frame le
    have hdr := header listedMeta (storedAfter link.program frame le) terms link.terms
    have addr := Address.marketCheck t (marketAcc p xs) (pid s p xs) _
      listedMeta.address (by omega)
    rw [← link.marketResult t valid] at addr
    have enabled (u : SvmState) (ok : OwnerContext.address (marketAcc p xs) (pid s p xs) t = .ok () u) :=
      eligible ma (keepInput ma (Nat.le_trans le link.aboveM) (marketFrame t u _ _ (by omega) ok))
        (keepInput terms (Nat.le_trans le link.aboveA) (marketFrame t u _ _ (by omega) ok))
        link.size link.terms
    simp only [Admitted,RiskWire.schema,link.dataAccount,link.terms,Bool.and_eq_true,beq_iff_eq,
      Bool.not_false,and_true,and_assoc]
    constructor
    · rintro ⟨u,_,head,ok,mode⟩
      obtain ⟨prog,disc⟩ := hdr.mp head
      obtain ⟨cross,ver,allowed,domain⟩ := (enabled u ok).mp mode
      exact ⟨(authority link).mp ⟨t,auth⟩,cross,prog,disc,ver,domain,allowed,addr.mp ⟨u,ok⟩⟩
    · rintro ⟨_,cross,prog,disc,ver,domain,allowed,derived⟩
      obtain ⟨u,ok⟩ := addr.mpr derived
      exact ⟨u,auth,hdr.mpr ⟨prog,disc⟩,ok,(enabled u ok).mpr ⟨cross,ver,allowed,domain⟩⟩
  constructor
  · rintro ⟨t,u,valid⟩
    exact (check t valid.1).mp ⟨u,valid⟩
  · intro h
    obtain ⟨t,auth⟩ := (authority link).mpr h.1
    exact ⟨t,(check t auth).mpr h⟩

theorem specification (r : Runtime) (owner raw listed out : Raw) :
    OwnerContract.Attached r owner raw listed ([owner,out,listed],[]) ↔
      Admitted r owner raw listed ∧ Membership.update raw (target listed) = some out := by
  rw [← OwnerContract.attach_iff r ⟨0,0⟩]
  simp [Membership.dispatch,Membership.run,Option.bind_eq_some_iff,
    OwnerContract.guarded,Admitted,target,and_assoc]

theorem commit {s : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {owner raw listed out : Raw} (link : Linked s p xs r owner raw listed)
    (spec : OwnerContract.Attached r owner raw listed ([owner,out,listed],[])) :
    ∃ post, Owner.entry p s = .ok () post ∧ Effects s post (parent p xs) out := by
  obtain ⟨ok,yes⟩ := (specification ..).mp spec
  obtain ⟨t,u,valid⟩ := (accounts link).mpr ok
  exact execute link.toInput valid yes

theorem acceptedImage {s post : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {owner raw listed : Raw} (link : Linked s p xs r owner raw listed)
    (ok : Owner.entry p s = .ok () post) :
    ∃ out, OwnerContract.Attached r owner raw listed ([owner,out,listed],[]) ∧
      Effects s post (parent p xs) out := by
  obtain ⟨valid,out,yes,frame⟩ := exactOutput link.toInput ok
  exact ⟨out,(specification ..).mpr ⟨(accounts link).mp valid,yes⟩,frame⟩

theorem refused {s : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {owner raw listed : Raw} (link : Linked s p xs r owner raw listed) :
    (∃ code scratch, Owner.entry p s = .err code scratch) ↔
      ¬∃ out, OwnerContract.Attached r owner raw listed ([owner,out,listed],[]) := by
  constructor
  · rintro ⟨code,scratch,err⟩ ⟨out,ok⟩
    obtain ⟨post,yes,_⟩ := commit link ok
    rw [err] at yes
    contradiction
  · intro no
    cases h : Owner.entry p s with
    | err code scratch => exact ⟨code,scratch,rfl⟩
    | ok val post =>
      cases val
      obtain ⟨out,spec,_⟩ := acceptedImage link h
      exact False.elim (no ⟨out,spec⟩)

end Program.OwnerAdmission
