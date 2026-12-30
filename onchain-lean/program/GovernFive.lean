import GovernEdit

namespace Program.GovernFive
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput
open GovernRoute GovernGate
open OwnerPair (message program)
open GovernEdit

/-! Factor the authorization, the checked revision and the two final
images. The diagnostic for a bad request precedes overflow. -/

def Authorized (e : Env) (g p d m st : Raw) :=
  GovernContract.Root e g p d ∧ GovernContract.Pair e d m st

def Request (e : Env) (g p d m st : Raw) (ix : Bytes) (allowed : Bool)
    (update : UInt64 → Raw × Raw) : Prop :=
  ∀ z, GovernContract.Contract e ix [g,p,d,m,st] z ↔
    Authorized e g p d m st ∧ allowed = true ∧ ∃ n, Transfer.next (word st 42) = some n ∧
      z = ([g,p,d,(update n).1,(update n).2],[])

theorem statusRequest (e : Env) (g p d m st : Raw) (ix : Bytes)
    (tag : ix.take 8 = [101,175,83,107,200,141,155,182]) (len : ix.length = 17) :
    Request e g p d m st ix (statusAllowed st ix)
      (fun n => (m,changed st (UInt8.ofNat (read ix 16 1)) n)) := by
  intro z
  simp [GovernContract.Contract,GovernContract.StatusChange,GovernContract.Configure,
    Authorized,tag,len,statusAllowed,OwnerMove.amount,changed,Transfer.next_iff]
  rw [Governance.status_iff]
  grind

theorem configRequest (e : Env) (g p d m st : Raw) (ix : Bytes)
    (tag : ix.take 8 = [235,252,189,200,118,201,5,252]) (len : ix.length = 52) :
    Request e g p d m st ix (configAllowed st ix) (configured m st ix) := by
  intro z
  simp [GovernContract.Contract,GovernContract.StatusChange,GovernContract.Configure,
    Authorized,tag,len,configAllowed,OwnerMove.amount,configured,config,feed,Transfer.next_iff]
  grind

def Agrees (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (e : Env) (g p d m st : Raw) (ix : Bytes) (allowed : Bool) (step : SvmStep Unit) : Prop :=
  match step with
  | .err code u =>
      (¬ ∃ z, GovernContract.Contract e ix [g,p,d,m,st] z) ∧ OwnerReceipt.visible s step = s ∧
      (Authorized e g p d m st →
        traceOf u = traceOf s ∧ code = if allowed then 6010 else 6007)
  | .ok _ post => ∃ a b, GovernContract.Contract e ix [g,p,d,m,st] ([g,p,d,a,b],[]) ∧
      OwnerTriple.Effects s post (data i xs 3) (data i xs 4) a b []

theorem receipt {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {g p d m st : Raw} {ix : Bytes}
    {allowed : Bool} {update : UInt64 → Raw × Raw}
    (link : Linked s i xs len e g p d m st ix) (count : xs.length = 5)
    (req : Request e g p d m st ix allowed update)
    (run : ∀ u, admitted s i xs len u → Images s u i xs m st ix →
      Result u (data i xs 3) (data i xs 4) st allowed update (Govern.entry i s)) :
    Agrees s i xs e g p d m st ix allowed (Govern.entry i s) := by
  by_cases auth : Authorized e g p d m st
  case neg =>
    cases step : Govern.entry i s with
    | ok v post =>
      cases v
      exact False.elim (auth ((ready link).mp (passed link count step)))
    | err code u => exact ⟨fun ⟨z,h⟩ => auth ((req z).mp h).1,rfl,fun a => False.elim (auth a)⟩
  obtain ⟨t,ok⟩ := (ready link).mpr auth
  have views := images link ok
  have result := run t ok views
  unfold Result at result
  cases allow : allowed
  · rw [allow,ite_eq_right (by decide : ¬false = true)] at result
    rw [result]
    exact ⟨fun ⟨z,h⟩ => Bool.false_ne_true (allow.symm.trans ((req z).mp h).2.1),
      rfl,fun _ => ⟨views.frame.trace,rfl⟩⟩
  rw [allow,ite_eq_left rfl] at result
  cases rev : Transfer.next (word st 42) with
  | none =>
    rw [rev] at result
    obtain ⟨t',err,quiet⟩ := result
    rw [err]
    refine ⟨?_,rfl,fun _ => ⟨quiet.trans views.frame.trace,rfl⟩⟩
    rintro ⟨z,h⟩
    obtain ⟨_,_,_,v,_⟩ := (req z).mp h
    rw [rev] at v
    contradiction
  | some n =>
    rw [rev] at result
    obtain ⟨post,commit,writes⟩ := result
    rw [commit]
    exact ⟨_,_,(req _).mpr ⟨auth,allow,n,rev,rfl⟩,writes.left,writes.right,fun k le a b =>
      (writes.frame k a b).trans (views.frame.keep k le),
      by rw [OwnerTriple.noneLogged];exact writes.quiet.trans views.frame.trace⟩

theorem status {s : SvmState} {i full : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {g p d m st : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d m st ix) (count : xs.length = 5) (len : ix.length = 17)
    (tag : ix.take 8 = [101,175,83,107,200,141,155,182]) :
    Agrees s i xs e g p d m st ix (statusAllowed st ix) (Govern.entry i s) := by
  have wide : 17 ≤ full := by have := link.length;rw [UInt64.le_iff_toNat_le];change 17 ≤ full.toNat;omega
  apply receipt link count (statusRequest e g p d m st ix tag len)
  rintro u ⟨t,a,b⟩ views
  have disc : u.readU64 (message i xs) = 0xb69b8dc86b53af65 :=
    (AccountImage.tagEq views.input (by omega) _).mpr tag
  rw [marketReady link.serialized count a b,ite_eq_left wide,disc,ite_eq_left rfl]
  exact GovernEdit.status views.market views.status views.input link.ms link.ss len link.apart

theorem configure {s : SvmState} {i full : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {g p d m st : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d m st ix) (count : xs.length = 5) (len : ix.length = 52)
    (tag : ix.take 8 = [235,252,189,200,118,201,5,252]) :
    Agrees s i xs e g p d m st ix (configAllowed st ix) (Govern.entry i s) := by
  have wide : 17 ≤ full := by have := link.length;rw [UInt64.le_iff_toNat_le];change 17 ≤ full.toNat;omega
  apply receipt link count (configRequest e g p d m st ix tag len)
  rintro u ⟨t,a,b⟩ views
  have disc : u.readU64 (message i xs) = 0xfc05c976c8bdfceb :=
    (AccountImage.tagEq views.input (by omega) _).mpr tag
  have long : 52 ≤ full := by have := link.length;rw [UInt64.le_iff_toNat_le];change 52 ≤ full.toNat;omega
  rw [marketReady link.serialized count a b,ite_eq_left wide,disc,
    ite_eq_right (by decide : ¬(0xfc05c976c8bdfceb:Ptr) = 0xb69b8dc86b53af65),
    ite_eq_left ⟨long,rfl⟩]
  exact GovernEdit.configuration views.market views.status views.input link.ms link.ss len
    link.apart link.tail

theorem accepted {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d m st : Raw} {ix : Bytes} {allowed : Bool}
    (proof : Agrees s i xs e g p d m st ix allowed (Govern.entry i s)) :
    GovernProof.Success (Govern.entry i s) ↔ ∃ z, GovernContract.Contract e ix [g,p,d,m,st] z := by
  cases step : Govern.entry i s with
  | err code u =>
    rw [step] at proof
    exact ⟨fun ⟨_,ok⟩ => by contradiction,fun h => False.elim (proof.1 h)⟩
  | ok v post =>
    rw [step] at proof
    obtain ⟨_,_,h,_⟩ := proof
    exact ⟨fun _ => ⟨_,h⟩,fun _ => ⟨post,by cases v;rfl⟩⟩

end Program.GovernFive
