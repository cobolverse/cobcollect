// SPDX-License-Identifier: MIT
import {compile} from '../engine/vendor/cobgl/src/cobgl.js'
export function factory(text) {
  const make=new Function(compile(text,{target:'js',file:'FACTORY.cbl'}).code)
  return settings=>{
    const {L,RUN}=make()
    Object.assign(L,settings)
    return {L,tick(){RUN();return L}}
  }
}
