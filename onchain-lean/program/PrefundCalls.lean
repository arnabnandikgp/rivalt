import Prefund
import ProducerStage

namespace Program.PrefundCalls
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (ownerPtr)
open CreateInvoke (returned)
variable {s t u : SvmState} {g d y pid space seeds current amount : Ptr}

/-- These relations name each actual buffer, syscall state and zero
return. Transfer uses no PDA signer and both single-account calls use
the same signer group. -/
def Transfer (s t : SvmState) (g d y amount : Ptr) :=
  ∃ buf w, Prefund.transferBuffer g d y amount s = .ok buf w ∧
    sysInvokeSignedC buf (buf+72) 2 0 0 w = .ok 0 t

def Allocate (s t : SvmState) (d y space seeds : Ptr) :=
  ∃ buf w, Prefund.allocateBuffer d y space s = .ok buf w ∧
    sysInvokeSignedC buf (buf+56) 1 (seeds+96) 1 w = .ok 0 t

def Assign (s t : SvmState) (d y pid seeds : Ptr) :=
  ∃ buf w, Prefund.assignBuffer d y pid s = .ok buf w ∧
    sysInvokeSignedC buf (buf+56) 1 (seeds+96) 1 w = .ok 0 t

def TopUp (s t : SvmState) (g d y required current : Ptr) :=
  if current < required then Transfer s t g d y (required-current) else t = s

theorem transfer : Prefund.transfer g d y amount s = .ok () t ↔ Transfer s t g d y amount := by
  simp only [Prefund.transfer,Transfer,bind_ok_iff,require_ok_iff,beq_iff_eq]
  grind

theorem allocate : Prefund.allocate d y space seeds s = .ok () t ↔ Allocate s t d y space seeds := by
  simp only [Prefund.allocate,Allocate,bind_ok_iff,require_ok_iff,beq_iff_eq]
  grind

theorem assign : Prefund.assign d y pid seeds s = .ok () t ↔ Assign s t d y pid seeds := by
  simp only [Prefund.assign,Assign,bind_ok_iff,require_ok_iff,beq_iff_eq]
  grind

theorem topUp : Prefund.topUp g d y amount current s = .ok () t ↔ TopUp s t g d y amount current := by
  rw [Prefund.topUp,TopUp]
  split
  · exact transfer
  · rw [pure_ok_iff];simp [eq_comm]

def Paid (s u : SvmState) (g d y space current required : Ptr) :=
  ∃ r, Create.rent space s = .ok required r ∧ TopUp r u g d y required current

def Issued (s t : SvmState) (g d y pid space seeds current required : Ptr) :=
  ∃ u v, Paid s u g d y space current required ∧
    Allocate u v d y space seeds ∧ Assign v t d y pid seeds

theorem issued : Prefund.invoke g d y pid space seeds current s = .ok () t ↔
    (∃ required, Issued s t g d y pid space seeds current required) ∧ returned t d pid space := by
  simp only [Prefund.invoke,bind_ok_iff,OwnerContext.one,topUp,allocate,assign,
    AccountView.dataLen,rawLoadU64,SvmStep.ok.injEq,Owner.check,require_ok_iff,beq_iff_eq,
    requireKeyEq_ok_iff,returned]
  constructor
  · rintro ⟨req,r,rent,u,top,v,alloc,w,last,_,_,⟨rfl,rfl⟩,_,⟨len,rfl⟩,key,rfl⟩
    exact ⟨⟨req,u,v,⟨r,rent,top⟩,alloc,last⟩,len,key⟩
  · rintro ⟨⟨req,u,v,⟨r,rent,top⟩,alloc,last⟩,len,key⟩
    exact ⟨req,r,rent,u,top,v,alloc,t,last,_,_,⟨rfl,rfl⟩,_,⟨len,rfl⟩,key,rfl⟩

end Program.PrefundCalls
