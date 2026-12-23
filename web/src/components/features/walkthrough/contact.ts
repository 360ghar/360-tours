import * as THREE from 'three';
import { FullScreenQuad } from 'three/examples/jsm/postprocessing/Pass.js';

const vertexShader = /* glsl */ `
  varying vec2 pixel;
  void main() {
    pixel=uv;
    gl_Position=vec4(position.xy,0.,1.);
  }`;

const depth = /* glsl */ `
  varying vec2 pixel;
  uniform sampler2D sourceDepth;
  uniform vec2 lens;
  uniform vec2 range;
  uniform vec2 stepSize;
  uniform vec2 screen;
  float distanceToEye(vec2 uv) {
    float z=texture2D(sourceDepth,uv).r;
    return range.x/(range.y-z);
  }
`;

// Reconstruct local geometry from the depth buffer. A rotating spiral gathers
// nearby surfaces on the visible side of the tangent plane. Reject far samples
// across doorways and samples beyond the edge of the screen.
const gather =
  depth +
  /* glsl */ `
  vec3 pointAt(vec2 uv){
    vec2 texel=(floor(uv*screen)+.5)/screen;
    return vec3((texel*2.-1.)*lens,-1.)*distanceToEye(texel);
  }
  void main(){
    vec3 center=pointAt(pixel);
    vec3 normal=normalize(cross(dFdx(center),dFdy(center)));
    float noise=fract(52.9829189*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))));
    float phase=noise*6.2831853;
    vec2 dir=vec2(cos(phase),sin(phase));
    float shade=0.;
    float radius=clamp(-.35/center.z,.025,.32);
    for(int i=0;i<18;i++){
      float t=(float(i)+.65+noise*.34)/18.;
      vec2 sampleUV=pixel + dir * (radius*t*t / (2.*lens) + stepSize);
      vec3 delta=pointAt(sampleUV)-center;
      float len=length(delta);
      float projection=dot(normal,delta)/max(len,.0001);
      float valid=step(0.,min(min(sampleUV.x,sampleUV.y),min(1.-sampleUV.x,1.-sampleUV.y)));
      shade+=valid*max(0.,projection-.08)*(1.-smoothstep(.04,.51,len));
      dir=mat2(-.737369,.67549,-.67549,-.737369)*dir;
    }
    gl_FragColor=vec4(clamp(1.-shade*.142,.09,1.),0.,0.,1.);
  }`;

// A depth-aware resolve avoids a dark outline on the near side of silhouettes.
const resolve =
  depth +
  /* glsl */ `
  uniform sampler2D source;
  uniform sampler2D contact;
  void main(){
    float z=distanceToEye(pixel);
    float occ=0.,total=0.;
    for(int x=-1; x<=1; x++) for(int y=-1; y<=1; y++){
      vec2 uv=pixel+vec2(float(x),float(y))*stepSize;
      float weight=1./(1.+abs(distanceToEye(uv)-z)*90.);
      occ+=texture2D(contact,uv).r*weight;
      total+=weight;
    }
    vec3 color=texture2D(source,pixel).rgb*(occ/total);
    // Approximate gradual lens falloff on wide interior views.
    vec2 margin=pixel-.5;
    float transmission=1.-.56*dot(margin,margin);
    gl_FragColor=vec4(color*transmission,1.);
    #include <tonemapping_fragment>
    #include <colorspace_fragment>
  }`;

export function contactPass(renderer: THREE.WebGLRenderer, scene: THREE.Scene) {
  const gl = renderer.getContext() as WebGL2RenderingContext;
  const supports = (format: number) => {
    const counts: Int32Array | null = gl.getInternalformatParameter(
      gl.RENDERBUFFER,
      format,
      gl.SAMPLES
    );
    return !!counts?.some(n => n >= 2);
  };
  const multisample =
    matchMedia('(pointer:fine)').matches && supports(gl.RGBA16F) && supports(gl.DEPTH_COMPONENT24);
  const target = new THREE.WebGLRenderTarget(1, 1, {
    type: THREE.HalfFloatType,
    depthTexture: new THREE.DepthTexture(1, 1),
    samples: multisample ? 2 : 0,
  });
  const shadows = new THREE.WebGLRenderTarget(1, 1, {
    format: THREE.RedFormat,
    depthBuffer: false,
  });
  const uniforms = {
    sourceDepth: { value: target.depthTexture },
    lens: { value: new THREE.Vector2() },
    range: { value: new THREE.Vector2() },
    stepSize: { value: new THREE.Vector2() },
    screen: { value: new THREE.Vector2() },
    source: { value: target.texture },
    contact: { value: shadows.texture },
  };
  function pass(fragmentShader: string) {
    return new FullScreenQuad(
      new THREE.ShaderMaterial({
        vertexShader,
        fragmentShader,
        uniforms,
        depthTest: false,
        depthWrite: false,
      })
    );
  }
  const ao = pass(gather);
  const output = pass(resolve);
  const pixels = new THREE.Vector2();
  return {
    render(camera: THREE.PerspectiveCamera, scale: number) {
      const { near, far } = camera;
      const half = Math.tan((camera.fov * Math.PI) / 360);
      uniforms.lens.value.set(camera.aspect * half, half);
      uniforms.range.value.set((near * far) / (far - near), far / (far - near));
      renderer.getDrawingBufferSize(pixels);
      const x = Math.max(1, Math.round(pixels.x * scale)),
        y = Math.max(1, Math.round(pixels.y * scale));
      target.setSize(x, y);
      uniforms.screen.value.set(x, y);
      shadows.setSize(Math.ceil(x * 0.6), Math.ceil(y * 0.6));
      uniforms.stepSize.value.set(1 / shadows.width, 1 / shadows.height);
      renderer.setRenderTarget(target);
      renderer.render(scene, camera);
      renderer.setRenderTarget(shadows);
      ao.render(renderer);
      renderer.setRenderTarget(null);
      output.render(renderer);
    },
    dispose() {
      target.dispose();
      shadows.dispose();
      ao.material.dispose();
      ao.dispose();
      output.material.dispose();
      output.dispose();
    },
  };
}
