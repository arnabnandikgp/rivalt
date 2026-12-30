import CashToken

namespace Program.CashPrincipal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

def id (d : Raw) := UInt16.ofNat (Wire.read d.data 10 2)

def Domain (r : Runtime) (d : Raw) :=
  d.account.program = r.clearing ∧ d.data.length = 82 ∧
  d.data.take 8 = [167,191,231,63,146,41,115,27] ∧ byte d 8 = 7 ∧
    r.derive (.domain (id d)) (byte d 9) = some d.account.key

/-! Reuse the generic record check for this one domain lookup. The cash
runtime takes a typed seed and the stored bump. -/
def env (r : Runtime) (d : Raw) : Env :=
  ⟨r,fun _ => (r.derive (.domain (id d)) (byte d 9)).map fun k => (k,byte d 9),⟨0,0⟩⟩

variable {s : SvmState} {owner ma dp pid : Ptr} {o m d : Raw} {r : Runtime}

theorem domainStep (im : Image s dp d) (sz : d.data.length = 82)
    (prog : Address.Stored s pid r.clearing) (room : 88 ≤ s.stackSp.toNat)
    (answer : r.derive (.domain (id d)) (byte d 9) = GovernLookup.domainResult s dp pid) :
    Spec s (Create.domainRecord dp pid s) 88 (Domain r d) := by
  have view : CreateMargin.View s dp pid (env r d) d :=
    ⟨im,sz,prog,room,by simp [Derives,env,answer]⟩
  apply GovernCheck.change (CreateMargin.checked view)
  simp [domain,Governance.record,RiskWire.schema,env,Domain,im.dataAccount,and_assoc]

theorem marginStep (h : OwnerMargin.View s owner ma pid r o m) (sig : o.signer = true) :
    Spec s (Owner.requireMargin owner ma pid 6005 s) 104 (OwnerContract.Active r o m) := by
  have ready (t : SvmState) (ok : Owner.requireMargin owner ma pid 6005 s = .ok () t) :
      OwnerContract.Active r o m ∧ Frame s t 104 := by
    have init := OwnerMargin.initialized h sig ok
    obtain ⟨u,fr,_,eq⟩ := OwnerMargin.prepared h init 6005
    rw [eq] at ok
    split at ok
    · rename_i yes
      cases ok
      exact ⟨(OwnerContract.active_iff ..).mp yes,fr.level,fr.above.keep,fr.trace⟩
    · contradiction
  refine ⟨⟨by rintro ⟨t,ok⟩;exact (ready t ok).1,?_⟩,fun t ok => (ready t ok).2⟩
  intro active
  obtain ⟨_,writable,program,_,tag,_,_,count,key,seed⟩ := show OwnerContract.Active r o m from active
  have init : OwnerMargin.Initialized r o m := ⟨sig,writable,program,tag,key,seed,count⟩
  obtain ⟨t,_,_,eq⟩ := OwnerMargin.prepared h init 6005
  exact ⟨t,by rw [eq,ite_eq_left ((OwnerContract.active_iff ..).mpr active)]⟩

end Program.CashPrincipal
